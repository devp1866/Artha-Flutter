import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:artha/core/database/artha_local_db.dart';
import 'package:artha/core/services/offline_cache_service.dart';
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
          amount: 120,
          date: DateTime(2026, 11, 2),
          note: 'Coffee',
          createdAt: DateTime(2026, 11, 2, 10),
        ),
        Expense(
          id: 'e2',
          userId: 'u1',
          categoryId: 'food',
          amount: 450,
          date: DateTime(2026, 11, 15),
          note: 'Lunch',
          createdAt: DateTime(2026, 11, 15, 13),
        ),
        Expense(
          id: 'e3',
          userId: 'u1',
          categoryId: 'travel',
          amount: 900,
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
      expect(monthlyTotals['food'], 570);
      expect(monthlyTotals['travel'], 900);
    });

    test('tracks subscription previous_amount when price changes on update', () async {
      final cache = OfflineCacheService(prefs, db);
      await cache.initAndWarm('u1');

      final initialSub = Subscription(
        id: 'sub-1',
        userId: 'u1',
        name: 'Netflix',
        amount: 649,
        categoryId: 'entertainment',
        billingCycle: 'monthly',
        nextRenewalDate: DateTime(2026, 12, 5),
        isActive: true,
      );
      await cache.saveLocalSubscription(initialSub);
      expect(cache.getSubscriptionPriceChanges('u1'), isEmpty);

      final hikedSub = initialSub.copyWith(amount: 799);
      await cache.saveLocalSubscription(hikedSub);

      final changes = cache.getSubscriptionPriceChanges('u1');
      expect(changes['sub-1'], isNotNull);
      expect(changes['sub-1']!.previousAmount, 649);
    });
  });

  group('SharedPreferences -> SQLite Migration & Warm Hydration', () {
    test('migrates legacy SharedPreferences JSON blobs once and clears bloat', () async {
      final exp = Expense(
        id: 'legacy-e1',
        userId: 'u-mig',
        categoryId: 'food',
        amount: 320,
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
        amount: 250,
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
        amount: 999,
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
      expect(cache.getCachedLedgerEntries('u-mig')?.first.amount, 250);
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
}
