import 'dart:convert';
import 'dart:io';

import 'package:artha/core/database/artha_local_db.dart';
import 'package:artha/core/services/backup_service.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/core/utils/transaction_text_parser.dart';
import 'package:artha/features/accounts/models/account.dart';
import 'package:artha/features/demo/demo_mode_service.dart';
import 'package:artha/features/demo/demo_repositories.dart';
import 'package:artha/features/demo/widgets/demo_mode_banner.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/history/providers/history_paginated_provider.dart';
import 'package:artha/features/home/providers/home_layout_provider.dart';
import 'package:artha/features/incomes/models/income.dart';
import 'package:artha/features/incomes/services/cash_flow_calculator.dart';
import 'package:artha/features/settings/models/recurring_expense.dart';
import 'package:artha/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('5A & 5B: Accounts, Incomes, SQLite v3->v4 & Cash Flow', () {
    test('Account and Income round-trip cleanly with integer Money', () {
      final now = DateTime(2026, 12, 23, 10, 0);
      final acc = Account(
        id: 'acc-1',
        userId: 'u-1',
        name: 'HDFC UPI',
        type: AccountType.upi,
        createdAt: now,
      );
      final decodedAcc = Account.fromMap(acc.toMap());
      expect(decodedAcc.name, 'HDFC UPI');
      expect(decodedAcc.type, AccountType.upi);
      expect(decodedAcc.isArchived, isFalse);

      final inc = Income(
        id: 'inc-1',
        userId: 'u-1',
        amount: const Money.fromMinorUnits(7500050),
        source: 'Salary',
        accountId: acc.id,
        date: now,
        note: 'Dec salary',
        createdAt: now,
      );
      final decodedInc = Income.fromMap(inc.toMap());
      expect(decodedInc.amount, const Money.fromMinorUnits(7500050));
      expect(decodedInc.source, 'Salary');
      expect(decodedInc.accountId, 'acc-1');
    });

    test('SQLite v3 upgrades cleanly to v4 keeping existing expenses', () async {
      final tempDir = Directory.systemTemp.createTempSync('artha_v3_v4_');
      final dbPath = p.join(tempDir.path, 'legacy_v3.db');

      try {
        final rawV3 = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 3,
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE expenses (
                  id TEXT PRIMARY KEY,
                  user_id TEXT NOT NULL,
                  category_id TEXT NOT NULL,
                  amount INTEGER NOT NULL,
                  expense_date TEXT NOT NULL,
                  year_month TEXT NOT NULL,
                  note TEXT,
                  import_job_id TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT,
                  tags_json TEXT NOT NULL
                )
              ''');
              await db.insert('expenses', {
                'id': 'exp-old',
                'user_id': 'u-1',
                'category_id': 'food',
                'amount': 25000,
                'expense_date': '2026-12-01T00:00:00.000',
                'year_month': '2026-12',
                'note': 'Old lunch',
                'import_job_id': null,
                'created_at': '2026-12-01T12:00:00.000',
                'updated_at': null,
                'tags_json': '[]',
              });
            },
          ),
        );
        await rawV3.close();

        final upgraded = await ArthaLocalDb.open(
          pathOverride: dbPath,
          factory: databaseFactoryFfi,
        );
        try {
          final expenses = await upgraded.getAllExpenses('u-1');
          expect(expenses, hasLength(1));
          expect(expenses.single.id, 'exp-old');
          expect(expenses.single.accountId, isNull);
          expect(expenses.single.amount, const Money.fromMinorUnits(25000));

          final acc = Account(
            id: 'acc-new',
            userId: 'u-1',
            name: 'Cash',
            type: AccountType.cash,
            createdAt: DateTime(2026, 12, 23),
          );
          await upgraded.upsertAccount(acc);
          expect(await upgraded.getAccounts('u-1'), hasLength(1));

          final inc = Income(
            id: 'inc-new',
            userId: 'u-1',
            amount: const Money.fromMinorUnits(5000000),
            source: 'Salary',
            accountId: acc.id,
            date: DateTime(2026, 12, 1),
            createdAt: DateTime(2026, 12, 1),
          );
          await upgraded.upsertIncome(inc);
          expect(await upgraded.getAllIncomes('u-1'), hasLength(1));
        } finally {
          await upgraded.close();
        }
      } finally {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      }
    });

    test('offline queue coalescing merges account/income updates and deletes', () {
      final t1 = DateTime(2026, 12, 1, 10);
      final t2 = DateTime(2026, 12, 1, 11);
      final t3 = DateTime(2026, 12, 1, 12);

      final insInc = OfflineMutation(
        id: 'm1',
        userId: 'u1',
        action: OfflineAction.insertIncome,
        payload: {'id': 'inc-1', 'source': 'Salary', 'amount_paise': 5000000},
        createdAt: t1,
      );
      final updInc = OfflineMutation(
        id: 'm2',
        userId: 'u1',
        action: OfflineAction.updateIncome,
        payload: {'id': 'inc-1', 'source': 'Salary Bonus', 'amount_paise': 6000000},
        createdAt: t2,
      );
      final step1 = OfflineCacheService.coalesceQueue([insInc], updInc);
      expect(step1.queue, hasLength(1));
      expect(step1.queue.single.action, OfflineAction.insertIncome);
      expect(step1.queue.single.payload['amount_paise'], 6000000);

      final delInc = OfflineMutation(
        id: 'm3',
        userId: 'u1',
        action: OfflineAction.deleteIncome,
        payload: {'id': 'inc-1'},
        createdAt: t3,
      );
      final step2 = OfflineCacheService.coalesceQueue(step1.queue, delInc);
      expect(step2.queue, hasLength(1));
      expect(step2.queue.single.action, OfflineAction.deleteIncome);

      final insAcc = OfflineMutation(
        id: 'a1',
        userId: 'u1',
        action: OfflineAction.insertAccount,
        payload: {'id': 'acc-1', 'name': 'Wallet', 'is_archived': false},
        createdAt: t1,
      );
      final archAcc = OfflineMutation(
        id: 'a2',
        userId: 'u1',
        action: OfflineAction.archiveAccount,
        payload: {'id': 'acc-1', 'is_archived': true},
        createdAt: t2,
      );
      final stepAcc = OfflineCacheService.coalesceQueue([insAcc], archAcc);
      expect(stepAcc.queue, hasLength(1));
      expect(stepAcc.queue.single.action, OfflineAction.insertAccount);
      expect(stepAcc.queue.single.payload['is_archived'], isTrue);
    });

    test('computeMonthlyCashFlow handles budget, income fallback, no-limit, and no double-counted bills', () {
      final month = DateTime(2026, 12, 1);
      final today = DateTime(2026, 12, 22); // 10 days left incl. Dec 22..31

      final paidBillExpense = Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'bills',
        amount: const Money.fromMinorUnits(100000),
        date: DateTime(2026, 12, 5),
        note: 'Internet bill',
        createdAt: DateTime(2026, 12, 5),
      );
      final recurringPaid = RecurringExpense(
        id: 'r1',
        userId: 'u1',
        name: 'Internet',
        categoryId: 'bills',
        amount: const Money.fromMinorUnits(100000),
        frequency: 'monthly',
        nextDate: DateTime(2026, 12, 25),
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
      );
      final recurringUnpaid = RecurringExpense(
        id: 'r2',
        userId: 'u1',
        name: 'Rent',
        categoryId: 'bills',
        amount: const Money.fromMinorUnits(500000),
        frequency: 'monthly',
        nextDate: DateTime(2026, 12, 28),
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
      );

      // With overall budget: (10,000 - 1,000 - 5,000) / 10 = 400/day
      final withBudget = computeMonthlyCashFlow(
        monthIncome: const Money.fromMinorUnits(2000000),
        overallBudget: const Money.fromMinorUnits(1000000),
        monthExpenses: [paidBillExpense],
        recurringBills: [recurringPaid, recurringUnpaid],
        month: month,
        today: today,
      );
      expect(withBudget.hasBudgetOrIncome, isTrue);
      expect(withBudget.unpaidBillsDue, const Money.fromMinorUnits(500000));
      expect(withBudget.safeToSpendToday, const Money.fromMinorUnits(40000));

      // No budget: falls back to income (8,000 - 1,000 - 5,000) / 10 = 200/day
      final incomeOnly = computeMonthlyCashFlow(
        monthIncome: const Money.fromMinorUnits(800000),
        overallBudget: Money.zero,
        monthExpenses: [paidBillExpense],
        recurringBills: [recurringPaid, recurringUnpaid],
        month: month,
        today: today,
      );
      expect(incomeOnly.safeToSpendToday, const Money.fromMinorUnits(20000));
      expect(incomeOnly.balance, const Money.fromMinorUnits(700000));

      // Neither budget nor income -> null safeToSpendToday
      final noneSet = computeMonthlyCashFlow(
        monthIncome: Money.zero,
        overallBudget: Money.zero,
        monthExpenses: [paidBillExpense],
        recurringBills: const [],
        month: month,
        today: today,
      );
      expect(noneSet.hasBudgetOrIncome, isFalse);
      expect(noneSet.safeToSpendToday, isNull);
    });

    test('HistoryFilters filters by accountIds cleanly', () {
      final e1 = Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'food',
        amount: const Money.fromMinorUnits(10000),
        date: DateTime(2026, 12, 10),
        accountId: 'acc-upi',
        createdAt: DateTime(2026, 12, 10),
      );
      final e2 = Expense(
        id: 'e2',
        userId: 'u1',
        categoryId: 'food',
        amount: const Money.fromMinorUnits(20000),
        date: DateTime(2026, 12, 11),
        accountId: 'acc-cash',
        createdAt: DateTime(2026, 12, 11),
      );
      final filtered = filterAndSortExpenses(
        expenses: [e1, e2],
        filters: const HistoryFilters(accountIds: ['acc-upi']),
        categories: const [],
      );
      expect(filtered.map((e) => e.id).toList(), ['e1']);
    });

    test('legacy backup JSON without accounts/incomes restores cleanly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(backupServiceProvider);

      final legacyJson = jsonEncode({
        'app': 'Artha',
        'version': 2,
        'exported_at': '2026-12-01T00:00:00.000',
        'data': {
          'expenses': [
            {
              'id': 'e1',
              'user_id': 'u1',
              'category_id': 'food',
              'amount_paise': 15000,
              'expense_date': '2026-12-01T00:00:00.000',
              'created_at': '2026-12-01T00:00:00.000',
              'tags': [],
            },
          ],
        },
      });
      final pkg = service.parseBackupPackage(legacyJson);
      expect(pkg.expenses, hasLength(1));
      expect(pkg.accounts, isEmpty);
      expect(pkg.incomes, isEmpty);
    });
  });

  group('5C: Share to Artha parser & duplicate detection', () {
    test('parses bank/UPI debit and credit alerts plus UPI screenshots', () {
      final debit = parseSharedTransaction(
        'Rs. 450.00 debited from A/c XX1234 at Swiggy on 23-Dec via UPI Ref 123456',
      );
      expect(debit, isNotNull);
      expect(debit!.isCredit, isFalse);
      expect(debit.amount, const Money.fromMinorUnits(45000));
      expect(debit.categoryHint, 'food');

      final salaryCredit = parseSharedTransaction(
        'INR 75,000.00 credited to your A/c XX9988 towards Salary on 01-Dec.',
      );
      expect(salaryCredit, isNotNull);
      expect(salaryCredit!.isCredit, isTrue);
      expect(salaryCredit.amount, const Money.fromMinorUnits(7500000));

      final gpayShot = parseSharedTransaction(
        'Payment Successful\nPaid to Blue Tokai Coffee\n₹320.00\nUPI transaction ID 432198765432',
      );
      expect(gpayShot, isNotNull);
      expect(gpayShot!.isUpiScreenshot, isTrue);
      expect(gpayShot.isCredit, isFalse);
      expect(gpayShot.amount, const Money.fromMinorUnits(32000));

      final phonepeReceived = parseSharedTransaction(
        'PhonePe\nReceived from Acme Studio\n₹12,500.00\nCompleted',
      );
      expect(phonepeReceived, isNotNull);
      expect(phonepeReceived!.isCredit, isTrue);
      expect(phonepeReceived.amount, const Money.fromMinorUnits(1250000));
    });

    test('rejects OTP and promotional spam messages', () {
      expect(
        parseSharedTransaction(
          'Your OTP is 482910 for login. Do not share this verification code with anyone.',
        ),
        isNull,
      );
      expect(
        parseSharedTransaction(
          'Congratulations! Pre-approved instant loan up to Rs. 5,00,000. Apply now!',
        ),
        isNull,
      );
      expect(
        parseSharedTransaction(
          'Flat 40% off exclusive offer! Use promo code SAVE40 today.',
        ),
        isNull,
      );
    });

    test('detects likely duplicates within +/-1 day', () {
      final exp = Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'food',
        amount: const Money.fromMinorUnits(32000),
        date: DateTime(2026, 12, 22),
        createdAt: DateTime(2026, 12, 22),
      );
      expect(
        findLikelyDuplicateExpense(
          existing: [exp],
          amount: const Money.fromMinorUnits(32000),
          date: DateTime(2026, 12, 23),
        ),
        isNotNull,
      );
      expect(
        findLikelyDuplicateExpense(
          existing: [exp],
          amount: const Money.fromMinorUnits(32000),
          date: DateTime(2026, 12, 28),
        ),
        isNull,
      );
    });
  });

  group('5D: Isolated Demo Mode', () {
    test('seeds 3 months locally and wipes demo DB file completely', () async {
      final tempDir = Directory.systemTemp.createTempSync('artha_demo_test_');
      final demoPath = p.join(tempDir.path, demoDbFileName);
      final db = await DemoModeManager.openAndSeed(
        pathOverride: demoPath,
        factory: databaseFactoryFfi,
        nowOverride: DateTime(2026, 12, 23),
      );

      final expRepo = DemoExpenseRepository(db);
      final accRepo = DemoAccountRepository(db);
      final incRepo = DemoIncomeRepository(db);

      expect(await accRepo.fetchAll(demoUserId), hasLength(4));
      expect((await expRepo.fetchAll(userId: demoUserId)).length, 18);
      expect((await incRepo.fetchAll(userId: demoUserId)).length, 4);

      await DemoModeManager.wipeAndClose(db, pathOverride: demoPath);
      expect(File(demoPath).existsSync(), isFalse);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
  });

  group('5E: Simpler Home default, l10n (en/hi/gu) & large-text a11y', () {
    test('default Home layout enables only core cards for new users', () {
      final defaults = HomeLayoutConfig.defaults();
      expect(defaults.isEnabled(HomeSectionId.heroSummary), isTrue);
      expect(defaults.isEnabled(HomeSectionId.cashFlow), isTrue);
      expect(defaults.isEnabled(HomeSectionId.recentActivity), isTrue);
      expect(defaults.isEnabled(HomeSectionId.alerts), isFalse);
      expect(defaults.isEnabled(HomeSectionId.topCategories), isFalse);
      expect(defaults.isEnabled(HomeSectionId.quickPresets), isFalse);
    });

    testWidgets('renders localized strings in en, hi, and gu with large text', (
      tester,
    ) async {
      for (final locale in [
        const Locale('en'),
        const Locale('hi'),
        const Locale('gu'),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              demoModeActiveProvider.overrideWith((ref) => true),
            ],
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.buildTheme(brightness: Brightness.dark),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.6),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    final l10n = AppLocalizations.of(ctx);
                    return Column(
                      children: [
                        const DemoModeBanner(),
                        Text(l10n.safeToSpendToday),
                        Text(l10n.tryDemoMode),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Exit Demo'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
