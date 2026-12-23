import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/accounts/models/account.dart';
import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/incomes/models/income.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/tags/models/tag.dart';
import '../database/artha_local_db.dart';
import '../errors/app_error.dart';
import '../theme/theme_provider.dart';
import '../utils/money.dart';

part 'offline_cache_migration.dart';
part 'offline_cache_expenses.dart';
part 'offline_cache_ledger.dart';
part 'offline_cache_catalog.dart';
part 'offline_cache_coalesce.dart';
part 'offline_cache_queue.dart';
part 'offline_cache_accounts.dart';

enum OfflineAction {
  insertExpense,
  updateExpense,
  deleteExpense,
  insertLedgerEntry,
  updateLedgerEntry,
  settleLedgerEntry,
  settleAllLedgerEntriesForPerson,
  deleteLedgerEntry,
  insertLedgerPerson,
  updateLedgerPerson,
  deleteLedgerPerson,
  insertCategory,
  deleteCategory,
  insertTag,
  deleteTag,
  insertAccount,
  updateAccount,
  archiveAccount,
  insertIncome,
  updateIncome,
  deleteIncome,
}

class OfflineMutation {
  final String id;
  final String userId;
  final OfflineAction action;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  const OfflineMutation({
    required this.id,
    required this.userId,
    required this.action,
    required this.payload,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'userId': userId,
        'action': action.name,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
      };

  factory OfflineMutation.fromMap(Map<String, dynamic> map) => OfflineMutation(
        id: map['id'] as String,
        userId: map['userId'] as String,
        action: OfflineAction.values.byName(map['action'] as String),
        payload: Map<String, dynamic>.from(map['payload'] as Map),
        createdAt: DateTime.parse(map['createdAt'] as String),
      );
}

/// Thrown when persisting or updating the local offline mutation queue fails.
class OfflineQueueException implements Exception {
  final String message;
  final Object? cause;
  const OfflineQueueException(this.message, [this.cause]);

  @override
  String toString() => message;
}

class FailedMutation {
  final OfflineMutation mutation;
  final String errorMessage;
  final DateTime failedAt;

  const FailedMutation({
    required this.mutation,
    required this.errorMessage,
    required this.failedAt,
  });

  Map<String, dynamic> toMap() => {
        'mutation': mutation.toMap(),
        'errorMessage': errorMessage,
        'failedAt': failedAt.toIso8601String(),
      };

  factory FailedMutation.fromMap(Map<String, dynamic> map) => FailedMutation(
        mutation: OfflineMutation.fromMap(
          Map<String, dynamic>.from(map['mutation'] as Map),
        ),
        errorMessage: map['errorMessage'] as String? ?? 'Unknown sync error',
        failedAt: DateTime.tryParse(map['failedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

final arthaLocalDbProvider = Provider<ArthaLocalDb?>((ref) => null);

final offlineCacheServiceProvider = Provider<OfflineCacheService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final db = ref.watch(arthaLocalDbProvider);
  return OfflineCacheService(prefs, db);
});

/// Offline-first local cache backed by indexed SQLite ([ArthaLocalDb]) with a
/// synchronous warm memory mirror for 0ms Riverpod initial states and an
/// idempotent one-time migration from legacy [SharedPreferences] JSON blobs.
class OfflineCacheService {
  final SharedPreferences _prefs;
  final ArthaLocalDb? _db;

  OfflineCacheService(this._prefs, [this._db]);

  static const _queueKey = 'artha_offline_mutation_queue';
  static const _failedQueueKey = 'artha_offline_failed_mutation_queue';
  static String _lastSyncedKey(String userId) =>
      'artha_last_synced_at_$userId';

  static const _migrationFlagKey = 'legacy_sp_migrated_v1';

  // Synchronous warm memory mirrors (populated by warmUp when _db is attached)
  final Map<String, Map<String, Expense>> _expensesByUser = {};
  final Set<String> _seededAllExpenses = {};
  final Set<String> _seededMonthKeys = {};
  final Map<String, List<LedgerPerson>> _ledgerPeople = {};
  final Map<String, List<LedgerEntry>> _ledgerEntries = {};
  final Map<String, List<CustomCategory>> _customCategories = {};
  final Map<String, List<Tag>> _tags = {};
  final Map<String, List<RecurringExpense>> _recurringExpenses = {};
  final Map<String, List<Subscription>> _subscriptions = {};
  final Map<String, List<Account>> _accounts = {};
  final Map<String, Map<String, Income>> _incomesByUser = {};
  final Set<String> _seededAllIncomes = {};
  final Map<String, Map<String, ({Money previousAmount, DateTime? changedAt})>>
      _subscriptionPriceChanges = {};
  final Map<String, DateTime> _lastSyncedAt = {};
  List<OfflineMutation> _queueCache = [];
  List<FailedMutation> _failedCache = [];
  bool _queueWarmed = false;

  bool get isSqliteBacked => _db != null;

  /// Migrates any legacy [SharedPreferences] JSON cache entries for [userId]
  /// into indexed SQLite tables once and hydrates the in-memory read mirror.
  Future<void> initAndWarm(String? userId) async {
    if (_db == null) return;

    await _warmGlobalQueues();

    if (userId == null || userId.isEmpty) return;
    await migrateLegacyPrefsIfNeeded(userId);
    await warmUpUser(userId);
  }

  Future<void> _warmGlobalQueues() async {
    final db = _db;
    if (db == null) return;
    final qRows = await db.getAllQueueRows();
    _queueCache = qRows.map(_mutationFromSqlRow).toList();

    final fRows = await db.getAllFailedRows();
    _failedCache = fRows.map(_failedFromSqlRow).toList();
    _queueWarmed = true;
  }

  Future<void> warmUpUser(String userId) async {
    final db = _db;
    if (db == null) return;
    if (!_queueWarmed) {
      await _warmGlobalQueues();
    }

    final meta = await db.getAllMetaForUser(userId);

    final expenses = await db.getAllExpenses(userId);
    _expensesByUser[userId] = {for (final e in expenses) e.id: e};
    if (meta['cached_all'] == '1' || expenses.isNotEmpty) {
      _seededAllExpenses.add(userId);
    }
    for (final entry in meta.entries) {
      if (entry.key.startsWith('cached_ym_') && entry.value == '1') {
        final ym = entry.key.substring('cached_ym_'.length);
        _seededMonthKeys.add('$userId|$ym');
      }
    }
    for (final e in expenses) {
      _seededMonthKeys.add('$userId|${ArthaLocalDb.yearMonthOf(e.date)}');
    }

    final people = await db.getLedgerPeople(userId);
    if (meta['cached_ledger_people'] == '1' || people.isNotEmpty) {
      _ledgerPeople[userId] = people;
    }

    final entries = await db.getLedgerEntries(userId);
    if (meta['cached_ledger_entries'] == '1' || entries.isNotEmpty) {
      _ledgerEntries[userId] = entries;
    }

    final categories = await db.getCustomCategories(userId);
    if (meta['cached_categories'] == '1' || categories.isNotEmpty) {
      _customCategories[userId] = categories;
    }

    final tags = await db.getTags(userId);
    if (meta['cached_tags'] == '1' || tags.isNotEmpty) {
      _tags[userId] = tags;
    }

    final recurring = await db.getRecurringExpenses(userId);
    if (meta['cached_recurring'] == '1' || recurring.isNotEmpty) {
      _recurringExpenses[userId] = recurring;
    }

    final subs = await db.getSubscriptions(userId);
    if (meta['cached_subscriptions'] == '1' || subs.isNotEmpty) {
      _subscriptions[userId] = subs;
    }
    _subscriptionPriceChanges[userId] =
        await db.getSubscriptionPriceChanges(userId);

    final accounts = await db.getAccounts(userId);
    if (meta['cached_accounts'] == '1' || accounts.isNotEmpty) {
      _accounts[userId] = accounts;
    }

    final incomes = await db.getAllIncomes(userId);
    _incomesByUser[userId] = {for (final i in incomes) i.id: i};
    if (meta['cached_all_incomes'] == '1' || incomes.isNotEmpty) {
      _seededAllIncomes.add(userId);
    }

    final syncedStr = meta['last_synced_at'];
    if (syncedStr != null) {
      final parsed = DateTime.tryParse(syncedStr);
      if (parsed != null) _lastSyncedAt[userId] = parsed;
    }
  }

  Future<void> clearUserCache(String userId) async {
    _expensesByUser.remove(userId);
    _seededAllExpenses.remove(userId);
    _seededMonthKeys.removeWhere((k) => k.startsWith('$userId|'));
    _ledgerPeople.remove(userId);
    _ledgerEntries.remove(userId);
    _customCategories.remove(userId);
    _tags.remove(userId);
    _recurringExpenses.remove(userId);
    _subscriptions.remove(userId);
    _accounts.remove(userId);
    _incomesByUser.remove(userId);
    _seededAllIncomes.remove(userId);
    _subscriptionPriceChanges.remove(userId);
    _lastSyncedAt.remove(userId);
    _queueCache.removeWhere((m) => m.userId == userId);
    _failedCache.removeWhere((f) => f.mutation.userId == userId);

    final db = _db;
    if (db != null) {
      await db.clearUserData(userId);
    }

    final prefix = 'artha_cache_expenses_${userId}_';
    final keysToDelete =
        _prefs.getKeys().where((k) => k.startsWith(prefix)).toList();
    for (final k in keysToDelete) {
      await _prefs.remove(k);
    }
    await _prefs.remove(_allExpensesKey(userId));
    await _prefs.remove(_ledgerPeopleKey(userId));
    await _prefs.remove(_ledgerEntriesKey(userId));
    await _prefs.remove(_customCategoriesKey(userId));
    await _prefs.remove(_tagsKey(userId));
    await _prefs.remove(_accountsKey(userId));
    await _prefs.remove(_incomesKey(userId));
    await _prefs.remove('cached_recurring_expenses_$userId');
    await _prefs.remove(_lastSyncedKey(userId));
    await clearMutations(userId);
  }

  List<Map<String, dynamic>> _safeDecodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.decode_list');
      return const [];
    }
  }

  static String _monthSeedKey(String userId, DateTime month) =>
      '$userId|${ArthaLocalDb.yearMonthOf(month)}';

  String _monthlyExpensesKey(String userId, DateTime month) =>
      'artha_cache_expenses_${userId}_${month.year}_${month.month}';

  String _allExpensesKey(String userId) => 'artha_cache_all_expenses_$userId';

  String _ledgerPeopleKey(String userId) => 'artha_cache_ledger_people_$userId';

  String _ledgerEntriesKey(String userId) =>
      'artha_cache_ledger_entries_$userId';

  String _customCategoriesKey(String userId) =>
      'artha_cache_custom_categories_$userId';

  String _tagsKey(String userId) => 'artha_cache_tags_$userId';

  String _accountsKey(String userId) => 'artha_cache_accounts_$userId';

  String _incomesKey(String userId) => 'artha_cache_incomes_$userId';

  /// Computes the coalesced queue after appending [incoming] and returns both
  /// the next ordered queue and the IDs of any superseded mutations to delete.
  static ({List<OfflineMutation> queue, List<String> removedIds}) coalesceQueue(
    List<OfflineMutation> existing,
    OfflineMutation incoming,
  ) =>
      _coalesceOfflineQueue(existing, incoming);
}
