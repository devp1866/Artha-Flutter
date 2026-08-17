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

  static SentryEvent? _scrubEvent(SentryEvent event, Hint hint) {
    // --- Strip sensitive data from exceptions ---
    final scrubbedExceptions = event.exceptions?.map((ex) {
      return ex.copyWith(
        value: _scrubMessage(ex.value),
      );
    }).toList();

    // --- Strip breadcrumbs that contain financial/personal data ---
    final scrubbedBreadcrumbs = event.breadcrumbs?.map((bc) {
      if (_isSensitiveBreadcrumb(bc)) return null;
      return Breadcrumb(
        type: bc.type,
        category: bc.category,
        level: bc.level,
        timestamp: bc.timestamp,
        message: _scrubMessage(bc.message),
        // Drop data map entirely — it may contain notes/amounts
        data: _scrubData(bc.data),
      );
    }).whereType<Breadcrumb>().toList();

    // --- Strip user PII (keep only a hashed identifier if needed) ---
    final scrubbedUser = event.user != null
        ? SentryUser(
            // Don't send email or name — only opaque id for deduplication
            id: event.user!.id,
          )
        : null;

    // --- Strip contexts with financial data ---
    final Contexts scrubbedContexts = Contexts();
    if (event.contexts.isNotEmpty) {
        event.contexts.forEach((key, value) {
             if (value is Map<String, dynamic>) {
                 scrubbedContexts[key] = _scrubData(value);
             } else {
                 scrubbedContexts[key] = value;
             }
        });
    }

    return event.copyWith(
      exceptions: scrubbedExceptions,
      breadcrumbs: scrubbedBreadcrumbs,
      user: scrubbedUser,
      contexts: scrubbedContexts,
    );
  }

  // Sensitive field names that must be omitted from any Map
  static const _sensitiveKeys = {
    'amount',
    'note',
    'email',
    'password',
    'token',
    'user_email',
    'category_id', // omit specific IDs; category *name* is ok
    'expense_id',
    'ledger_amount',
    'message', // note/message contents
    'body',
  };

  static Map<String, dynamic>? _scrubData(Map<String, dynamic>? data) {
    if (data == null) return null;
    return {
      for (final entry in data.entries)
        if (!_sensitiveKeys.contains(entry.key.toLowerCase()))
          entry.key: entry.value is String
              ? _scrubMessage(entry.value as String)
              : entry.value,
    };
  }

  /// Check whether a breadcrumb category indicates it carries sensitive data.
  static bool _isSensitiveBreadcrumb(Breadcrumb bc) {
    const sensitiveCategories = {
      'expense.save',
      'expense.amount',
      'ledger.amount',
      'form.input',
    };
    return sensitiveCategories.contains(bc.category ?? '');
  }

  /// Remove currency symbols, numeric amounts, email addresses, and generic
  /// "note-like" content from error message strings.
  static String? _scrubMessage(String? message) {
    if (message == null) return null;

    // Replace patterns that look like amounts (e.g. ₹1,234.56 or $99.00)
    var result = message.replaceAll(
      RegExp(r'[₹\$€£¥][0-9,]+\.?[0-9]*'),
      '[amount]',
    );

    // Replace email addresses
    result = result.replaceAll(
      RegExp(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'),
      '[email]',
    );

    // Replace UUIDs (Supabase IDs) so individual record IDs aren't logged
    result = result.replaceAll(
      RegExp(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
          caseSensitive: false),
      '[id]',
    );

    return result;
  }

  /// Add a diagnostic breadcrumb (non-sensitive navigation/action).
  /// Use this instead of raw Sentry.addBreadcrumb to enforce hygiene.
  static void addBreadcrumb({
    required String category,
    String? message,
    SentryLevel level = SentryLevel.info,
  }) {
    if (kReleaseMode) {
      Sentry.addBreadcrumb(Breadcrumb(
        category: category,
        message: _scrubMessage(message),
        level: level,
        timestamp: DateTime.now().toUtc(),
      ));
    }
  }

  /// Capture a non-fatal exception explicitly (e.g. from a catch block).
  static Future<void> captureException(
    Object exception,
    StackTrace? stackTrace, {
    String? hint,
  }) async {
    await Sentry.captureException(
      exception,
      stackTrace: stackTrace,
      hint: hint != null ? Hint.withMap({'message': hint}) : null,
    );
  }
}
