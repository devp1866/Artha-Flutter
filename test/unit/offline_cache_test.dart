import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/features/ledger/models/ledger_person.dart';
import 'package:artha/features/tags/models/tag.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late OfflineCacheService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = OfflineCacheService(prefs);
  });

  group('OfflineCacheService - Expense Cache', () {
    test('caches and retrieves monthly expenses', () async {
      final now = DateTime(2026, 10, 15);
      final expense = Expense(
        id: 'exp-1',
        userId: 'user-1',
        categoryId: 'food',
        amount: Money.fromMajor(250),
        date: now,
        note: 'Coffee',
        createdAt: now,
      );

      await service.cacheMonthlyExpenses('user-1', now, [expense]);
      final cached = service.getCachedMonthlyExpenses('user-1', now);

      expect(cached, isNotNull);
      expect(cached!.length, 1);
      expect(cached.first.id, 'exp-1');
      expect(cached.first.amount, Money.fromMajor(250));
    });

    test('saveLocalExpense updates monthly and all expenses cache optimistically', () async {
      final now = DateTime(2026, 10, 15);
      final exp1 = Expense(
        id: 'exp-1',
        userId: 'user-1',
        categoryId: 'food',
        amount: Money.fromMajor(100),
        date: now,
        createdAt: now,
      );

      await service.saveLocalExpense(exp1);

      final monthly = service.getCachedMonthlyExpenses('user-1', now);
      expect(monthly, isNotNull);
      expect(monthly!.length, 1);
      expect(monthly.first.id, 'exp-1');

      final all = service.getCachedAllExpenses('user-1');
      expect(all, isNotNull);
      expect(all!.length, 1);
      expect(all.first.id, 'exp-1');

      // Update existing
      final exp1Updated = exp1.copyWith(amount: Money.fromMajor(120));
      await service.saveLocalExpense(exp1Updated);

      final monthlyUpdated = service.getCachedMonthlyExpenses('user-1', now);
      expect(monthlyUpdated!.length, 1);
      expect(monthlyUpdated.first.amount, Money.fromMajor(120));
    });

    test('removeLocalExpense purges item from all cached months and all-expenses', () async {
      final now = DateTime(2026, 10, 15);
      final expense = Expense(
        id: 'exp-to-delete',
        userId: 'user-1',
        categoryId: 'bills',
        amount: Money.fromMajor(50),
        date: now,
        createdAt: now,
      );

      await service.saveLocalExpense(expense);
      expect(service.getCachedMonthlyExpenses('user-1', now)?.length, 1);

      await service.removeLocalExpense('exp-to-delete', 'user-1');

      expect(service.getCachedMonthlyExpenses('user-1', now)?.length, 0);
      expect(service.getCachedAllExpenses('user-1')?.length, 0);
    });
  });

  group('OfflineCacheService - Ledger Cache', () {
    test('caches and retrieves ledger people and entries', () async {
      final person = LedgerPerson(
        id: 'person-1',
        userId: 'user-1',
        name: 'Arun',
        createdAt: DateTime(2026, 10, 1),
      );

      final entry = LedgerEntry(
        id: 'entry-1',
        userId: 'user-1',
        personId: 'person-1',
        amount: Money.fromMajor(500),
        direction: LedgerDirection.owedToMe,
        date: DateTime(2026, 10, 15),
        isSettled: false,
        createdAt: DateTime(2026, 10, 15),
      );

      await service.saveLocalLedgerPerson(person);
      await service.saveLocalLedgerEntry(entry);

      final people = service.getCachedLedgerPeople('user-1');
      expect(people, isNotNull);
      expect(people!.length, 1);
      expect(people.first.name, 'Arun');

      final entries = service.getCachedLedgerEntries('user-1');
      expect(entries, isNotNull);
      expect(entries!.length, 1);
      expect(entries.first.amount, Money.fromMajor(500));
      expect(entries.first.isSettled, false);

      // Settle locally
      await service.settleLocalLedgerEntry('entry-1', 'user-1', true);
      final settledEntries = service.getCachedLedgerEntries('user-1');
      expect(settledEntries!.first.isSettled, true);

      // Settle all for person
      await service.settleAllLocalLedgerEntriesForPerson('person-1', 'user-1');
      final allSettled = service.getCachedLedgerEntries('user-1');
      expect(allSettled!.first.isSettled, true);

      // Remove locally
      await service.removeLocalLedgerEntry('entry-1', 'user-1');
      expect(service.getCachedLedgerEntries('user-1')?.length, 0);

      await service.removeLocalLedgerPerson('person-1', 'user-1');
      expect(service.getCachedLedgerPeople('user-1')?.length, 0);
    });
  });

  group('OfflineCacheService - FIFO Mutation Queue', () {
    test('enqueues mutations in FIFO order and handles removal & clear', () async {
      expect(service.getPendingCount('user-1'), 0);

      final m1 = OfflineMutation(
        id: 'm-1',
        userId: 'user-1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'exp-1', 'amount': 100},
        createdAt: DateTime(2026, 10, 15, 10, 0),
      );

      final m2 = OfflineMutation(
        id: 'm-2',
        userId: 'user-1',
        action: OfflineAction.insertLedgerEntry,
        payload: {'id': 'entry-1', 'amount': 200},
        createdAt: DateTime(2026, 10, 15, 10, 5),
      );

      final mOtherUser = OfflineMutation(
        id: 'm-3',
        userId: 'user-2',
        action: OfflineAction.deleteExpense,
        payload: {'id': 'exp-99'},
        createdAt: DateTime(2026, 10, 15, 10, 10),
      );

      await service.enqueueMutation(m1);
      await service.enqueueMutation(m2);
      await service.enqueueMutation(mOtherUser);

      expect(service.getPendingCount('user-1'), 2);
      expect(service.getPendingCount('user-2'), 1);

      final queue = service.getPendingMutations('user-1');
      expect(queue.length, 2);
      expect(queue[0].id, 'm-1');
      expect(queue[1].id, 'm-2');

      // Remove m-1
      await service.removeMutation('m-1');
      expect(service.getPendingCount('user-1'), 1);
      expect(service.getPendingMutations('user-1').first.id, 'm-2');

      // Clear mutations for user-1
      await service.clearMutations('user-1');
      expect(service.getPendingCount('user-1'), 0);
      expect(service.getPendingCount('user-2'), 1);
    });

    test('converts legacy queued decimal payloads and v2 paise payloads accurately for Supabase sync', () async {
      final legacyDecimal = OfflineMutation(
        id: 'm-legacy-dec',
        userId: 'user-1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e-legacy-1', 'amount': 19.99},
        createdAt: DateTime(2026, 10, 15, 12, 0),
      );
      final legacyWhole = OfflineMutation(
        id: 'm-legacy-int',
        userId: 'user-1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e-legacy-2', 'amount': 100},
        createdAt: DateTime(2026, 10, 15, 12, 1),
      );
      final v2Paise = OfflineMutation(
        id: 'm-v2',
        userId: 'user-1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e-v2', 'amount_paise': 25075},
        createdAt: DateTime(2026, 10, 15, 12, 2),
      );

      await service.enqueueMutation(legacyDecimal);
      await service.enqueueMutation(legacyWhole);
      await service.enqueueMutation(v2Paise);

      final queue = service.getPendingMutations('user-1');
      expect(Money.fromMap(queue[0].payload).toDecimalString(), '19.99');
      expect(Money.fromMap(queue[1].payload).toDecimalString(), '100.00');
      expect(Money.fromMap(queue[2].payload).toDecimalString(), '250.75');
    });
  });

  group('OfflineCacheService - Custom Categories', () {
    test('caches, retrieves, updates, and removes custom categories', () async {
      final now = DateTime(2026, 10, 15);
      final cat = CustomCategory(
        id: 'cat-1',
        userId: 'user-1',
        name: 'Gym & Fitness',
        icon: '58712',
        color: '4282339765',
        createdAt: now,
      );

      await service.saveLocalCustomCategory(cat);
      final cached = service.getCachedCustomCategories('user-1');

      expect(cached, isNotNull);
      expect(cached!.length, 1);
      expect(cached.first.name, 'Gym & Fitness');

      // Update
      final updated = cat.copyWith(color: '4294901760');
      await service.saveLocalCustomCategory(updated);
      final cachedUpdated = service.getCachedCustomCategories('user-1');
      expect(cachedUpdated!.length, 1);
      expect(cachedUpdated.first.color, '4294901760');

      // Remove
      await service.removeLocalCustomCategory('cat-1', 'user-1');
      expect(service.getCachedCustomCategories('user-1')?.length, 0);
    });
  });

  group('OfflineCacheService - Tags', () {
    test('caches, retrieves, and removes tags', () async {
      final t1 = Tag(id: 't-1', userId: 'user-1', name: 'Coffee');
      final t2 = Tag(id: 't-2', userId: 'user-1', name: 'Work');

      await service.saveLocalTag(t1);
      await service.saveLocalTag(t2);

      final tags = service.getCachedTags('user-1');
      expect(tags, isNotNull);
      expect(tags!.length, 2);
      expect(tags.first.name, 'Coffee');

      await service.removeLocalTag('t-1', 'user-1');
      final remaining = service.getCachedTags('user-1');
      expect(remaining!.length, 1);
      expect(remaining.first.name, 'Work');
    });
  });

  group('OfflineCacheService - Expense Aggregation', () {
    test('getAllLocallyCachedExpenses merges all-expenses and monthly caches with deduplication', () async {
      final date1 = DateTime(2026, 9, 10);
      final date2 = DateTime(2026, 10, 5);

      final exp1 = Expense(
        id: 'exp-sep',
        userId: 'user-1',
        categoryId: 'bills',
        amount: Money.fromMajor(300),
        date: date1,
        createdAt: date1,
      );
      final exp2 = Expense(
        id: 'exp-oct',
        userId: 'user-1',
        categoryId: 'food',
        amount: Money.fromMajor(150),
        date: date2,
        createdAt: date2,
      );

      // Cache across two different months
      await service.cacheMonthlyExpenses('user-1', date1, [exp1]);
      await service.cacheMonthlyExpenses('user-1', date2, [exp2]);

      final allAggregated = service.getAllLocallyCachedExpenses('user-1');
      expect(allAggregated.length, 2);
      expect(allAggregated.any((e) => e.id == 'exp-sep'), isTrue);
      expect(allAggregated.any((e) => e.id == 'exp-oct'), isTrue);
    });
  });
}
