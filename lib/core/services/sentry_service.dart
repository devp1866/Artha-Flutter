import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

// =============================================================================
// Sentry Data Scrubber
// Strips any personally identifiable or financially sensitive data before
// events are transmitted. Only structural/diagnostic data is sent.
// =============================================================================

class SentryService {
  /// Call once at app startup to configure the beforeSend hook.
  static BeforeSendCallback get beforeSend => _scrubEvent;

  @visibleForTesting
  static String? scrubMessageForTest(String? message) => scrubMessage(message);

  @visibleForTesting
  static Map<String, dynamic>? scrubDataForTest(Map<String, dynamic>? data) =>
      scrubData(data);

  static SentryEvent? _scrubEvent(SentryEvent event, Hint hint) {
    if (event.exceptions != null) {
      for (final ex in event.exceptions!) {
        ex.value = scrubMessage(ex.value);
      }
    }

    event.breadcrumbs = event.breadcrumbs?.map((bc) {
      if (_isSensitiveBreadcrumb(bc)) return null;
      return Breadcrumb(
        type: bc.type,
        category: bc.category,
        level: bc.level,
        timestamp: bc.timestamp,
        message: scrubMessage(bc.message),
        data: scrubData(bc.data),
      );
    }).whereType<Breadcrumb>().toList();

    event.user = event.user != null
        ? SentryUser(id: event.user!.id)
        : null;

    final Contexts scrubbedContexts = Contexts();
    if (event.contexts.isNotEmpty) {
      event.contexts.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          scrubbedContexts[key] = scrubData(value);
        } else {
          scrubbedContexts[key] = value;
        }
      });
    }
    event.contexts = scrubbedContexts;

    return event;
  }

  // Sensitive field names that must be omitted from any Map
  static const _sensitiveKeys = {
    'amount',
    'amount_paise',
    'note',
    'email',
    'password',
    'token',
    'access_token',
    'refresh_token',
    'authorization',
    'user_email',
    'phone',
    'mobile',
    'merchant',
    'merchant_name',
    'upi',
    'vpa',
    'sms',
    'bank_message',
    'category_id',
    'expense_id',
    'ledger_amount',
    'message',
    'body',
    'raw_text',
  };

  static Map<String, dynamic>? scrubData(Map<String, dynamic>? data) {
    if (data == null) return null;
    return {
      for (final entry in data.entries)
        if (!_sensitiveKeys.contains(entry.key.toLowerCase()))
          entry.key: entry.value is String
              ? scrubMessage(entry.value as String)
              : entry.value,
    };
  }

  static bool _isSensitiveBreadcrumb(Breadcrumb bc) {
    const sensitiveCategories = {
      'expense.save',
      'expense.amount',
      'ledger.amount',
      'form.input',
      'ocr.raw',
      'sms.parse',
    };
    return sensitiveCategories.contains(bc.category ?? '');
  }

  /// Remove currency amounts, emails, UUIDs, JWTs, bearer tokens, and phone
  /// numbers from error message strings.
  static String? scrubMessage(String? message) {
    if (message == null) return null;

    var result = message;

    // Redact Bearer tokens and JWTs
    result = result.replaceAll(
      RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false),
      'Bearer [token]',
    );
    result = result.replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'),
      '[jwt]',
    );

    // Replace currency amounts (e.g. ₹1,234.56 or $99.00)
    result = result.replaceAll(
      RegExp(r'[₹\$€£¥]\s?[0-9,]+\.?[0-9]*'),
      '[amount]',
    );

    // Replace email addresses
    result = result.replaceAll(
      RegExp(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'),
      '[email]',
    );

    // Replace UUIDs before phone numbers so trailing 12-hex-digit segments
    // aren't misread as phone numbers.
    result = result.replaceAll(
      RegExp(
        r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
        caseSensitive: false,
      ),
      '[id]',
    );

    // Replace phone numbers (10-15 digits with optional + and separators)
    result = result.replaceAll(
      RegExp(r'(?<!\w)\+?\d[\d\s\-()]{8,14}\d(?!\w)'),
      '[phone]',
    );

    return result;
  }

  /// Add a diagnostic breadcrumb (non-sensitive navigation/action).
  static void addBreadcrumb({
    required String category,
    String? message,
    SentryLevel level = SentryLevel.info,
  }) {
    if (kReleaseMode) {
      Sentry.addBreadcrumb(Breadcrumb(
        category: category,
        message: scrubMessage(message),
        level: level,
        timestamp: DateTime.now().toUtc(),
      ));
    }
  }

  /// Capture a non-fatal exception explicitly (e.g. from a catch block).
  /// Never throws if Sentry is disabled (unit tests / local dev).
  static Future<void> captureException(
    Object exception,
    StackTrace? stackTrace, {
    String? hint,
  }) async {
    try {
      await Sentry.captureException(
        exception,
        stackTrace: stackTrace,
        hint: hint != null ? Hint.withMap({'context': scrubMessage(hint) ?? ''}) : null,
      );
    } catch (e) {
      debugPrint('Sentry capture unavailable: ${e.runtimeType}');
    }
  }
}
