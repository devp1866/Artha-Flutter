import 'dart:async';
import 'dart:io';

import 'package:artha/core/errors/app_error.dart';
import 'package:artha/core/repositories/repository_interfaces.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/services/sentry_service.dart';
import 'package:artha/core/services/sync_helpers.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/analytics/models/budget.dart';
import 'package:artha/features/analytics/providers/budget_provider.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/expenses/providers/expense_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/rls_test_helpers.dart';

class _StubExpenseRepo implements IExpenseRepository {
  @override
  Future<List<Expense>> fetchAll({required String userId}) async => const [];

  @override
  Future<List<Expense>> fetchForRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) async =>
      const [];

  @override
  Future<List<Expense>> fetchMonth({
    required String userId,
    required DateTime month,
  }) async =>
      const [];

  @override
  Future<List<Expense>> fetchPage({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    List<String>? tagIds,
    String? searchText,
    int sortType = 0,
  }) async =>
      const [];

  @override
  Future<Expense> insert(Expense expense) async => expense;

  @override
  Future<void> bulkInsert(List<Expense> expenses) async {}

  @override
  Future<Expense> update(Expense expense) async => expense;

  @override
  Future<void> delete(String id, {String? userId}) async {}
}

class _StubBudgetRepo implements IBudgetRepository {
  @override
  Future<List<Budget>> fetchAll(String userId) async => [
        Budget(
          id: 'b-1',
          userId: userId,
          year: 2026,
          month: 12,
          amount: Money.fromMajor(5000),
        ),
      ];

  @override
  Future<List<Budget>> fetchForMonth({
    required String userId,
    required int year,
    required int month,
  }) =>
      fetchAll(userId);

  @override
  Future<void> insertBudget(Budget b) async {}

  @override
  Future<void> updateBudget(Budget b) async {}

  @override
  Future<void> deleteBudget(String id) async {}

  @override
  Future<int> copyBudgetsFromMonth({
    required String userId,
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  }) async =>
      0;
}

void main() {
  group('SentryService data scrubbing', () {
    test('redacts tokens, JWTs, amounts, emails, phones, and UUIDs', () {
      const sample =
          'Bearer abc123.def456== eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.sig123456789 '
          'paid ₹1,234.56 and \$42.00 to alice@example.com '
          'phone +91 98765 43210 ref 123e4567-e89b-12d3-a456-426614174000';

      final scrubbed = SentryService.scrubMessageForTest(sample)!;
      expect(scrubbed, isNot(contains('abc123')));
      expect(scrubbed, isNot(contains('eyJhbGci')));
      expect(scrubbed, isNot(contains('1,234.56')));
      expect(scrubbed, isNot(contains('42.00')));
      expect(scrubbed, isNot(contains('alice@example.com')));
      expect(scrubbed, isNot(contains('98765')));
      expect(scrubbed, isNot(contains('123e4567-e89b')));
      expect(scrubbed, contains('Bearer [token]'));
      expect(scrubbed, contains('[jwt]'));
      expect(scrubbed, contains('[amount]'));
      expect(scrubbed, contains('[email]'));
      expect(scrubbed, contains('[phone]'));
      expect(scrubbed, contains('[id]'));
    });

    test('strips sensitive financial and credential keys from event data', () {
      final scrubbed = SentryService.scrubDataForTest({
        'amount_paise': 250000,
        'amount': '2500.00',
        'note': 'Dinner at Spice Route',
        'merchant_name': 'Swiggy',
        'phone': '+919876543210',
        'upi': 'user@okaxis',
        'vpa': 'user@okaxis',
        'sms': 'Debited Rs 500',
        'bank_message': 'HDFC Alert',
        'token': 'secret',
        'access_token': 'secret',
        'refresh_token': 'secret',
        'authorization': 'Bearer xyz',
        'raw_text': 'OCR raw line',
        'context': 'Paid ₹120 on screen',
      })!;

      for (final forbidden in [
        'amount_paise',
        'amount',
        'note',
        'merchant_name',
        'phone',
        'upi',
        'vpa',
        'sms',
        'bank_message',
        'token',
        'access_token',
        'refresh_token',
        'authorization',
        'raw_text',
      ]) {
        expect(scrubbed.containsKey(forbidden), isFalse, reason: forbidden);
      }
      expect(scrubbed['context'], 'Paid [amount] on screen');
    });
  });

  group('classifyAppError', () {
    test('maps every failure category to the matching AppError subtype', () {
      final network = classifyAppError(const SocketException('offline'));
      expect(network, isA<NetworkError>());
      expect(network.shouldReport, isFalse);

      final timeout = classifyAppError(TimeoutException('timed out'));
      expect(timeout, isA<NetworkError>());

      final auth = classifyAppError(const AuthException('JWT expired'));
      expect(auth, isA<AuthError>());
      expect(auth.shouldReport, isFalse);

      final storage = classifyAppError(const OfflineQueueException('disk full'));
      expect(storage, isA<StorageError>());
      expect(storage.shouldReport, isTrue);

      final conflict = classifyAppError(
        const SyncConflictException(
          SyncConflictKind.staleEdit,
          'Changed elsewhere',
        ),
      );
      expect(conflict, isA<ConflictError>());
      expect(conflict.shouldReport, isFalse);

      final validation = classifyAppError(const FormatException('Bad amount'));
      expect(validation, isA<ValidationError>());
      expect(validation.userMessage, 'Bad amount');

      final unexpected = classifyAppError(StateError('boom'));
      expect(unexpected, isA<UnexpectedError>());
      expect(unexpected.shouldReport, isTrue);
    });
  });

  group('Repository interfaces via ProviderContainer', () {
    test('allows overriding expense and budget repositories cleanly', () async {
      final container = ProviderContainer(
        overrides: [
          expenseRepositoryProvider.overrideWithValue(_StubExpenseRepo()),
          budgetRepositoryProvider.overrideWithValue(_StubBudgetRepo()),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(expenseRepositoryProvider), isA<IExpenseRepository>());
      expect(container.read(budgetRepositoryProvider), isA<IBudgetRepository>());
      final budgets =
          await container.read(budgetRepositoryProvider).fetchAll('u-1');
      expect(budgets.single.amount, Money.fromMajor(5000));
    });
  });

  group('RLS test safety helpers', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('artha_rls_helper_');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('returns null for missing or placeholder .env files', () async {
      expect(await resolveRlsEnvConfig(File('${tempDir.path}/missing')), isNull);

      final placeholder = File('${tempDir.path}/.env.example')
        ..writeAsStringSync(
          'SUPABASE_URL=https://your-project.supabase.co\n'
          'SUPABASE_ANON_KEY=your-anon-key\n',
        );
      expect(await resolveRlsEnvConfig(placeholder), isNull);

      final valid = File('${tempDir.path}/.env.valid')
        ..writeAsStringSync(
          'SUPABASE_URL=https://abc123.supabase.co\n'
          'SUPABASE_ANON_KEY=anon-test-value\n',
        );
      final parsed = await resolveRlsEnvConfig(valid);
      expect(parsed?.url, 'https://abc123.supabase.co');
      expect(parsed?.anonKey, 'anon-test-value');
    });

    test('treats only SQLSTATE 42501 as an RLS denial', () {
      expect(
        isRlsDenialException(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isTrue,
      );
      expect(
        isRlsDenialException(
          const PostgrestException(message: 'server error', code: '500'),
        ),
        isFalse,
      );
      expect(
        isRlsDenialException(const SocketException('Failed host lookup')),
        isFalse,
      );
    });
  });
}
