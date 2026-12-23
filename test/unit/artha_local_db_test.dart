import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:artha/core/database/artha_local_db.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/features/ledger/models/ledger_person.dart';
import 'package:artha/features/settings/models/recurring_expense.dart';
import 'package:artha/features/subscriptions/models/subscription.dart';
import 'package:artha/features/tags/models/tag.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;
  late ArthaLocalDb db;
  late SharedPreferences prefs;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('artha_sqlite_test_');
    dbPath = p.join(tempDir.path, 'artha_test.db');
    db = await ArthaLocalDb.open(
      pathOverride: dbPath,
      factory: databaseFactoryFfi,
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('ArthaLocalDb Schema & Indexed SQL Queries', () {
    test('creates expected tables and composite indexes', () async {
      final tables = await db.rawDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tables.map((r) => r['name'] as String).toSet();
      expect(
        tableNames,
        containsAll([
          'expenses',
          'ledger_people',
          'ledger_entries',
          'custom_categories',
          'tags',
          'recurring_expenses',
          'subscriptions',
          'offline_queue',
          'failed_mutations',
          'sync_meta',
        ]),
      );

      final indexes = await db.rawDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );
      final indexNames = indexes.map((r) => r['name'] as String).toSet();
      expect(
        indexNames,
        containsAll([
          'idx_expenses_user_month',
          'idx_expenses_user_date',
          'idx_ledger_entries_user_person',
          'idx_subscriptions_user_renewal',
          'idx_offline_queue_user_created',
        ]),
      );
    });

    test('supports paginated filtered queries and monthly aggregation', () async {
      final cache = OfflineCacheService(prefs, db);
      await cache.initAndWarm('u1');

      final items = [
        Expense(
          id: 'e1',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(120),
          date: DateTime(2026, 11, 2),
          note: 'Coffee',
          createdAt: DateTime(2026, 11, 2, 10),
        ),
        Expense(
          id: 'e2',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(450),
          date: DateTime(2026, 11, 15),
          note: 'Lunch',
          createdAt: DateTime(2026, 11, 15, 13),
        ),
        Expense(
          id: 'e3',
          userId: 'u1',
          categoryId: 'travel',
          amount: Money.fromMajor(900),
          date: DateTime(2026, 11, 20),
          note: 'Uber Airport',
          createdAt: DateTime(2026, 11, 20, 8),
        ),
      ];

      await cache.cacheAllExpenses('u1', items);

      final pageFood = await cache.queryExpensesPageAsync(
        userId: 'u1',
        page: 0,
        categoryIds: ['food'],
        sortType: 2, // amount high to low
      );
      expect(pageFood.length, 2);
      expect(pageFood.first.id, 'e2');

      final monthlyTotals = await db.getMonthlyCategoryTotals(
        'u1',
        DateTime(2026, 11),
      );
      expect(monthlyTotals['food'], Money.fromMajor(570));
      expect(monthlyTotals['travel'], Money.fromMajor(900));
    });

    test('tracks subscription previous_amount when price changes on update', () async {
      final cache = OfflineCacheService(prefs, db);
      await cache.initAndWarm('u1');

      final initialSub = Subscription(
        id: 'sub-1',
        userId: 'u1',
        name: 'Netflix',
        amount: Money.fromMajor(649),
        categoryId: 'entertainment',
        billingCycle: 'monthly',
        nextRenewalDate: DateTime(2026, 12, 5),
        isActive: true,
      );
      await cache.saveLocalSubscription(initialSub);
      expect(cache.getSubscriptionPriceChanges('u1'), isEmpty);

      final hikedSub = initialSub.copyWith(amount: Money.fromMajor(799));
      await cache.saveLocalSubscription(hikedSub);

      final changes = cache.getSubscriptionPriceChanges('u1');
      expect(changes['sub-1'], isNotNull);
      expect(changes['sub-1']!.previousAmount, Money.fromMajor(649));
    });
  });

  group('SharedPreferences -> SQLite Migration & Warm Hydration', () {
    test('migrates legacy SharedPreferences JSON blobs once and clears bloat', () async {
      final exp = Expense(
        id: 'legacy-e1',
        userId: 'u-mig',
        categoryId: 'food',
        amount: Money.fromMajor(320),
        date: DateTime(2026, 10, 12),
        note: 'Legacy Chai',
        createdAt: DateTime(2026, 10, 12, 9),
      );
      final person = LedgerPerson(
        id: 'legacy-p1',
        userId: 'u-mig',
        name: 'Riya',
        createdAt: DateTime(2026, 10, 1),
      );
      final entry = LedgerEntry(
        id: 'legacy-l1',
        userId: 'u-mig',
        personId: 'legacy-p1',
        amount: Money.fromMajor(250),
        direction: LedgerDirection.owedToMe,
        date: DateTime(2026, 10, 5),
        isSettled: false,
        createdAt: DateTime(2026, 10, 5),
      );
      final cat = CustomCategory(
        id: 'legacy-c1',
        userId: 'u-mig',
        name: 'Pet Care',
        createdAt: DateTime(2026, 10, 2),
      );
      final tag = Tag(id: 'legacy-t1', userId: 'u-mig', name: 'urgent');
      final rec = RecurringExpense(
        id: 'legacy-r1',
        userId: 'u-mig',
        name: 'Broadband',
        amount: Money.fromMajor(999),
        frequency: 'monthly',
        nextDate: DateTime(2026, 12, 1),
        isActive: true,
        createdAt: DateTime(2026, 10, 1),
      );
      final mut = OfflineMutation(
        id: 'legacy-m1',
        userId: 'u-mig',
        action: OfflineAction.deleteExpense,
        payload: {'id': 'x'},
        createdAt: DateTime(2026, 10, 14),
      );

      SharedPreferences.setMockInitialValues({
        'artha_cache_all_expenses_u-mig': jsonEncode([exp.toMap()]),
        'artha_cache_ledger_people_u-mig': jsonEncode([person.toMap()]),
        'artha_cache_ledger_entries_u-mig': jsonEncode([entry.toMap()]),
        'artha_cache_custom_categories_u-mig': jsonEncode([cat.toMap()]),
        'artha_cache_tags_u-mig': jsonEncode([tag.toMap()]),
        'cached_recurring_expenses_u-mig': jsonEncode([rec.toMap()]),
        'artha_offline_mutation_queue': jsonEncode([mut.toMap()]),
        'app_currency_code': 'INR', // UI scalar setting must remain untouched!
      });
      prefs = await SharedPreferences.getInstance();

      final cache = OfflineCacheService(prefs, db);
      await cache.initAndWarm('u-mig');

      // Migrated records are immediately available via sync getters
      expect(cache.getCachedAllExpenses('u-mig')?.first.id, 'legacy-e1');
      expect(cache.getCachedLedgerPeople('u-mig')?.first.name, 'Riya');
      expect(cache.getCachedLedgerEntries('u-mig')?.first.amount, Money.fromMajor(250));
      expect(cache.getCachedCustomCategories('u-mig')?.first.name, 'Pet Care');
      expect(cache.getCachedTags('u-mig')?.first.name, 'urgent');
      expect(cache.getCachedRecurringExpenses('u-mig')?.first.name, 'Broadband');
      expect(cache.getPendingCount('u-mig'), 1);

      // Bloated legacy keys removed, scalar preference preserved
      expect(prefs.getString('artha_cache_all_expenses_u-mig'), isNull);
      expect(prefs.getString('cached_recurring_expenses_u-mig'), isNull);
      expect(prefs.getString('artha_offline_mutation_queue'), isNull);
      expect(prefs.getString('app_currency_code'), 'INR');

      // Re-opening fresh DB instance + cache service keeps persisted SQLite data
      await db.close();
      db = await ArthaLocalDb.open(
        pathOverride: dbPath,
        factory: databaseFactoryFfi,
      );
      final freshCache = OfflineCacheService(prefs, db);
      await freshCache.initAndWarm('u-mig');
      expect(freshCache.getCachedAllExpenses('u-mig')?.length, 1);
      expect(freshCache.getPendingCount('u-mig'), 1);

      // GDPR user purge removes all SQLite records cleanly
      await freshCache.clearUserCache('u-mig');
      expect(freshCache.getCachedAllExpenses('u-mig'), isNull);
      expect(freshCache.getPendingCount('u-mig'), 0);
      expect(await db.getAllExpenses('u-mig'), isEmpty);
    });
  });

  group('SQLite v1 REAL -> v2 INTEGER paise upgrade', () {
    test('migrates all monetary columns and preserves every row and queued change', () async {
      final v1Path = p.join(tempDir.path, 'artha_v1.db');
      final v1Db = await databaseFactoryFfi.openDatabase(
        v1Path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) async {
            await d.execute('''
              CREATE TABLE expenses (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                category_id TEXT NOT NULL,
                amount REAL NOT NULL,
                expense_date TEXT NOT NULL,
                year_month TEXT NOT NULL,
                note TEXT,
                import_job_id TEXT,
                created_at TEXT NOT NULL,
                tags_json TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE ledger_people (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE ledger_entries (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                person_id TEXT NOT NULL,
                amount REAL NOT NULL,
                direction TEXT NOT NULL,
                note TEXT,
                entry_date TEXT NOT NULL,
                is_settled INTEGER NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE custom_categories (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                icon TEXT,
                color TEXT,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE tags (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                color TEXT
              )
            ''');
            await d.execute('''
              CREATE TABLE recurring_expenses (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                category_id TEXT,
                amount REAL NOT NULL,
                frequency TEXT NOT NULL,
                next_date TEXT NOT NULL,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE subscriptions (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                amount REAL NOT NULL,
                category_id TEXT NOT NULL,
                billing_cycle TEXT NOT NULL,
                next_renewal_date TEXT NOT NULL,
                is_active INTEGER NOT NULL,
                previous_amount REAL,
                amount_changed_at TEXT
              )
            ''');
            await d.execute('''
              CREATE TABLE offline_queue (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                action TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE failed_mutations (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                action TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                created_at TEXT NOT NULL,
                error_message TEXT NOT NULL,
                failed_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE sync_meta (
                user_id TEXT NOT NULL,
                meta_key TEXT NOT NULL,
                meta_value TEXT NOT NULL,
                PRIMARY KEY (user_id, meta_key)
              )
            ''');
          },
        ),
      );

      // Seed v1 REAL rows (including tricky float values) and queued changes.
      await v1Db.insert('expenses', {
        'id': 'v1-e1',
        'user_id': 'u1',
        'category_id': 'food',
        'amount': 19.99,
        'expense_date': '2026-10-01T00:00:00.000',
        'year_month': '2026-10',
        'note': 'Float test',
        'import_job_id': null,
        'created_at': '2026-10-01T10:00:00.000',
        'tags_json': '[]',
      });
      await v1Db.insert('expenses', {
        'id': 'v1-e2',
        'user_id': 'u1',
        'category_id': 'food',
        'amount': 0.1,
        'expense_date': '2026-10-02T00:00:00.000',
        'year_month': '2026-10',
        'note': 'Dime test',
        'import_job_id': null,
        'created_at': '2026-10-02T10:00:00.000',
        'tags_json': '[]',
      });
      await v1Db.insert('expenses', {
        'id': 'v1-e3',
        'user_id': 'u1',
        'category_id': 'travel',
        'amount': 123456.78,
        'expense_date': '2026-10-03T00:00:00.000',
        'year_month': '2026-10',
        'note': 'Flight',
        'import_job_id': null,
        'created_at': '2026-10-03T10:00:00.000',
        'tags_json': '[]',
      });
      await v1Db.insert('ledger_entries', {
        'id': 'v1-l1',
        'user_id': 'u1',
        'person_id': 'p1',
        'amount': 450.5,
        'direction': 'gave',
        'note': 'Split',
        'entry_date': '2026-10-04T00:00:00.000',
        'is_settled': 0,
        'created_at': '2026-10-04T10:00:00.000',
      });
      await v1Db.insert('recurring_expenses', {
        'id': 'v1-r1',
        'user_id': 'u1',
        'name': 'Rent',
        'category_id': 'bills',
        'amount': 18000.0,
        'frequency': 'monthly',
        'next_date': '2026-11-01',
        'is_active': 1,
        'created_at': '2026-10-01T00:00:00.000',
      });
      await v1Db.insert('subscriptions', {
        'id': 'v1-s1',
        'user_id': 'u1',
        'name': 'Spotify',
        'amount': 149.0,
        'category_id': 'entertainment',
        'billing_cycle': 'monthly',
        'next_renewal_date': '2026-11-05',
        'is_active': 1,
        'previous_amount': 119.0,
        'amount_changed_at': '2026-10-01T00:00:00.000',
      });
      await v1Db.insert('subscriptions', {
        'id': 'v1-s2',
        'user_id': 'u1',
        'name': 'Cloud',
        'amount': 75.25,
        'category_id': 'bills',
        'billing_cycle': 'monthly',
        'next_renewal_date': '2026-11-10',
        'is_active': 1,
        'previous_amount': null,
        'amount_changed_at': null,
      });
      await v1Db.insert('offline_queue', {
        'id': 'q1',
        'user_id': 'u1',
        'action': 'insertExpense',
        'payload_json': jsonEncode({
          'id': 'queued-e1',
          'user_id': 'u1',
          'category_id': 'food',
          'amount': 19.99,
          'expense_date': '2026-10-05T00:00:00.000',
        }),
        'created_at': '2026-10-05T10:00:00.000',
      });
      await v1Db.insert('failed_mutations', {
        'id': 'fm1',
        'user_id': 'u1',
        'action': 'insertExpense',
        'payload_json': jsonEncode({'id': 'fail-e1', 'amount': 100}),
        'created_at': '2026-10-05T11:00:00.000',
        'error_message': 'Simulated error',
        'failed_at': '2026-10-05T11:05:00.000',
      });
      await v1Db.close();

      // Reopen via ArthaLocalDb (v2) to trigger onUpgrade migration.
      final upgraded = await ArthaLocalDb.open(
        pathOverride: v1Path,
        factory: databaseFactoryFfi,
      );
      addTearDown(() => upgraded.close());

      // Verify schema column types are INTEGER across all 4 tables.
      for (final check in [
        ('expenses', 'amount'),
        ('ledger_entries', 'amount'),
        ('recurring_expenses', 'amount'),
        ('subscriptions', 'amount'),
        ('subscriptions', 'previous_amount'),
      ]) {
        final cols = await upgraded.rawDb.rawQuery('PRAGMA table_info(${check.$1})');
        final col = cols.firstWhere((c) => c['name'] == check.$2);
        expect(col['type'], 'INTEGER', reason: '${check.$1}.${check.$2} must be INTEGER');
      }

      // Verify exact integer paise values and zero data loss.
      final expenses = await upgraded.getAllExpenses('u1');
      expect(expenses.length, 3);
      final byId = {for (final e in expenses) e.id: e};
      expect(byId['v1-e1']!.amount.minorUnits, 1999);
      expect(byId['v1-e2']!.amount.minorUnits, 10);
      expect(byId['v1-e3']!.amount.minorUnits, 12345678);

      final entries = await upgraded.getLedgerEntries('u1');
      expect(entries.length, 1);
      expect(entries.first.amount.minorUnits, 45050);

      final recurring = await upgraded.getRecurringExpenses('u1');
      expect(recurring.length, 1);
      expect(recurring.first.amount.minorUnits, 1800000);

      final subs = await upgraded.getSubscriptions('u1');
      expect(subs.length, 2);
      final subById = {for (final s in subs) s.id: s};
      expect(subById['v1-s1']!.amount.minorUnits, 14900);
      expect(subById['v1-s2']!.amount.minorUnits, 7525);
      final priceChanges = await upgraded.getSubscriptionPriceChanges('u1');
      expect(priceChanges['v1-s1']?.previousAmount.minorUnits, 11900);
      expect(priceChanges.containsKey('v1-s2'), isFalse);

      // Queued legacy decimal payload and dead-letter mutation are preserved.
      final queueRows = await upgraded.getAllQueueRows();
      expect(queueRows.length, 1);
      final queuePayload =
          jsonDecode(queueRows.first['payload_json'] as String) as Map<String, dynamic>;
      expect(Money.fromMap(queuePayload).toDecimalString(), '19.99');

      final failedRows = await upgraded.getAllFailedRows();
      expect(failedRows.length, 1);
      final failedPayload =
          jsonDecode(failedRows.first['payload_json'] as String) as Map<String, dynamic>;
      expect(Money.fromMap(failedPayload).toDecimalString(), '100.00');

      // Warm cache hydration also preserves every row and queued change.
      final cache = OfflineCacheService(prefs, upgraded);
      await cache.initAndWarm('u1');
      expect(cache.getPendingCount('u1'), 1);
      expect(cache.getFailedCount('u1'), 1);
      expect(
        Money.fromMap(cache.getPendingMutations('u1').first.payload).toDecimalString(),
        '19.99',
      );
    });
  });
}
