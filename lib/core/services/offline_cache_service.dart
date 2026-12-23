import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/tags/models/tag.dart';
import '../database/artha_local_db.dart';
import '../utils/money.dart';
import '../theme/theme_provider.dart';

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

    final syncedStr = meta['last_synced_at'];
    if (syncedStr != null) {
      final parsed = DateTime.tryParse(syncedStr);
      if (parsed != null) _lastSyncedAt[userId] = parsed;
    }
  }

  /// Atomically migrates legacy [SharedPreferences] blobs for [userId] into
  /// SQLite once and cleans up the legacy keys.
  Future<void> migrateLegacyPrefsIfNeeded(String userId) async {
    final db = _db;
    if (db == null) return;
    if (await db.getMeta(userId, _migrationFlagKey) == '1') return;

    final legacyKeysToRemove = <String>[];
    final expensesById = <String, Expense>{};
    final seededMonths = <String>{};
    var hasAllExpenses = false;

    final allRaw = _prefs.getString(_allExpensesKey(userId));
    if (allRaw != null && allRaw.isNotEmpty) {
      hasAllExpenses = true;
      for (final item in _safeDecodeList(allRaw)) {
        try {
          final e = Expense.fromMap(item);
          expensesById[e.id] = e;
        } catch (_) {}
      }
      legacyKeysToRemove.add(_allExpensesKey(userId));
    }

    final monthlyPrefix = 'artha_cache_expenses_${userId}_';
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(monthlyPrefix)) continue;
      legacyKeysToRemove.add(key);
      final raw = _prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      final suffix = key.substring(monthlyPrefix.length);
      final parts = suffix.split('_');
      if (parts.length == 2) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (y != null && m != null) {
          seededMonths.add('$y-${m.toString().padLeft(2, '0')}');
        }
      }
      for (final item in _safeDecodeList(raw)) {
        try {
          final e = Expense.fromMap(item);
          expensesById[e.id] = e;
        } catch (_) {}
      }
    }

    List<LedgerPerson>? people;
    final peopleRaw = _prefs.getString(_ledgerPeopleKey(userId));
    if (peopleRaw != null) {
      legacyKeysToRemove.add(_ledgerPeopleKey(userId));
      people = [];
      for (final item in _safeDecodeList(peopleRaw)) {
        try {
          people.add(LedgerPerson.fromMap(item));
        } catch (_) {}
      }
    }

    List<LedgerEntry>? entries;
    final entriesRaw = _prefs.getString(_ledgerEntriesKey(userId));
    if (entriesRaw != null) {
      legacyKeysToRemove.add(_ledgerEntriesKey(userId));
      entries = [];
      for (final item in _safeDecodeList(entriesRaw)) {
        try {
          entries.add(LedgerEntry.fromMap(item));
        } catch (_) {}
      }
    }

    List<CustomCategory>? categories;
    final catRaw = _prefs.getString(_customCategoriesKey(userId));
    if (catRaw != null) {
      legacyKeysToRemove.add(_customCategoriesKey(userId));
      categories = [];
      for (final item in _safeDecodeList(catRaw)) {
        try {
          categories.add(CustomCategory.fromMap(item));
        } catch (_) {}
      }
    }

    List<Tag>? tags;
    final tagsRaw = _prefs.getString(_tagsKey(userId));
    if (tagsRaw != null) {
      legacyKeysToRemove.add(_tagsKey(userId));
      tags = [];
      for (final item in _safeDecodeList(tagsRaw)) {
        try {
          tags.add(Tag.fromMap(item));
        } catch (_) {}
      }
    }

    List<RecurringExpense>? recurring;
    final recurringKey = 'cached_recurring_expenses_$userId';
    final recurringRaw = _prefs.getString(recurringKey);
    if (recurringRaw != null) {
      legacyKeysToRemove.add(recurringKey);
      recurring = [];
      for (final item in _safeDecodeList(recurringRaw)) {
        try {
          recurring.add(RecurringExpense.fromMap(item));
        } catch (_) {}
      }
    }

    final lastSyncedRaw = _prefs.getString(_lastSyncedKey(userId));
    if (lastSyncedRaw != null) {
      legacyKeysToRemove.add(_lastSyncedKey(userId));
    }

    // Queue & failed queue entries belonging to this user
    final userQueue = <OfflineMutation>[];
    final remainingQueueMaps = <Map<String, dynamic>>[];
    final queueRaw = _prefs.getString(_queueKey);
    if (queueRaw != null && queueRaw.isNotEmpty) {
      for (final item in _safeDecodeList(queueRaw)) {
        try {
          final mut = OfflineMutation.fromMap(item);
          if (mut.userId == userId) {
            userQueue.add(mut);
          } else {
            remainingQueueMaps.add(item);
          }
        } catch (_) {}
      }
    }

    final userFailed = <FailedMutation>[];
    final remainingFailedMaps = <Map<String, dynamic>>[];
    final failedRaw = _prefs.getString(_failedQueueKey);
    if (failedRaw != null && failedRaw.isNotEmpty) {
      for (final item in _safeDecodeList(failedRaw)) {
        try {
          final fm = FailedMutation.fromMap(item);
          if (fm.mutation.userId == userId) {
            userFailed.add(fm);
          } else {
            remainingFailedMaps.add(item);
          }
        } catch (_) {}
      }
    }

    await db.transaction((txn) async {
      final batch = txn.batch();

      for (final e in expensesById.values) {
        batch.insert(
          'expenses',
          ArthaLocalDb.expenseToRow(e),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      if (hasAllExpenses) {
        batch.insert(
          'sync_meta',
          {'user_id': userId, 'meta_key': 'cached_all', 'meta_value': '1'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final ym in seededMonths) {
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ym_$ym',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (people != null) {
        for (final pItem in people) {
          batch.insert(
            'ledger_people',
            ArthaLocalDb.ledgerPersonToRow(pItem),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ledger_people',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (entries != null) {
        for (final entry in entries) {
          batch.insert(
            'ledger_entries',
            ArthaLocalDb.ledgerEntryToRow(entry),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ledger_entries',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (categories != null) {
        for (final c in categories) {
          batch.insert(
            'custom_categories',
            ArthaLocalDb.customCategoryToRow(c),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_categories',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (tags != null) {
        for (final t in tags) {
          batch.insert(
            'tags',
            ArthaLocalDb.tagToRow(t),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {'user_id': userId, 'meta_key': 'cached_tags', 'meta_value': '1'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (recurring != null) {
        for (final r in recurring) {
          batch.insert(
            'recurring_expenses',
            ArthaLocalDb.recurringToRow(r),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_recurring',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (lastSyncedRaw != null) {
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'last_synced_at',
            'meta_value': lastSyncedRaw,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final m in userQueue) {
        batch.insert(
          'offline_queue',
          {
            'id': m.id,
            'user_id': m.userId,
            'action': m.action.name,
            'payload_json': jsonEncode(m.payload),
            'created_at': m.createdAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      for (final f in userFailed) {
        batch.insert(
          'failed_mutations',
          {
            'id': f.mutation.id,
            'user_id': f.mutation.userId,
            'action': f.mutation.action.name,
            'payload_json': jsonEncode(f.mutation.payload),
            'created_at': f.mutation.createdAt.toIso8601String(),
            'error_message': f.errorMessage,
            'failed_at': f.failedAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      batch.insert(
        'sync_meta',
        {
          'user_id': userId,
          'meta_key': _migrationFlagKey,
          'meta_value': '1',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await batch.commit(noResult: true);
    });

    // Purge bloated legacy cache entries from SharedPreferences
    for (final key in legacyKeysToRemove) {
      await _prefs.remove(key);
    }
    if (queueRaw != null) {
      if (remainingQueueMaps.isEmpty) {
        await _prefs.remove(_queueKey);
      } else {
        await _prefs.setString(_queueKey, jsonEncode(remainingQueueMaps));
      }
    }
    if (failedRaw != null) {
      if (remainingFailedMaps.isEmpty) {
        await _prefs.remove(_failedQueueKey);
      } else {
        await _prefs.setString(_failedQueueKey, jsonEncode(remainingFailedMaps));
      }
    }

    await _warmGlobalQueues();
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
    } catch (_) {
      return const [];
    }
  }

  static String _monthSeedKey(String userId, DateTime month) =>
      '$userId|${ArthaLocalDb.yearMonthOf(month)}';

  // ===========================================================================
  // Expense Cache
  // ===========================================================================

  String _monthlyExpensesKey(String userId, DateTime month) =>
      'artha_cache_expenses_${userId}_${month.year}_${month.month}';

  String _allExpensesKey(String userId) =>
      'artha_cache_all_expenses_$userId';

  Future<void> cacheMonthlyExpenses(
    String userId,
    DateTime month,
    List<Expense> expenses,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        final ym = ArthaLocalDb.yearMonthOf(month);
        final map = _expensesByUser.putIfAbsent(userId, () => {});
        map.removeWhere(
          (_, e) => e.date.year == month.year && e.date.month == month.month,
        );
        for (final e in expenses) {
          map[e.id] = e;
        }
        _seededMonthKeys.add(_monthSeedKey(userId, month));
        await db.replaceMonthExpenses(userId, month, expenses);
        await db.setMeta(userId, 'cached_ym_$ym', '1');
        return;
      }

      final jsonList = expenses.map((e) => e.toMap()).toList();
      await _prefs.setString(
        _monthlyExpensesKey(userId, month),
        jsonEncode(jsonList),
      );
    } catch (_) {}
  }

  List<Expense>? getCachedMonthlyExpenses(String userId, DateTime month) {
    try {
      if (_db != null) {
        final key = _monthSeedKey(userId, month);
        final map = _expensesByUser[userId];
        if (!_seededMonthKeys.contains(key) &&
            !_seededAllExpenses.contains(userId)) {
          return null;
        }
        final list = (map?.values ?? const <Expense>[])
            .where(
              (e) => e.date.year == month.year && e.date.month == month.month,
            )
            .toList()
          ..sort((a, b) {
            final dCmp = b.date.compareTo(a.date);
            return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
          });
        return list;
      }

      final raw = _prefs.getString(_monthlyExpensesKey(userId, month));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Expense.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheAllExpenses(String userId, List<Expense> expenses) async {
    try {
      final db = _db;
      if (db != null) {
        final map = <String, Expense>{for (final e in expenses) e.id: e};
        _expensesByUser[userId] = map;
        _seededAllExpenses.add(userId);
        for (final e in expenses) {
          _seededMonthKeys.add(_monthSeedKey(userId, e.date));
        }
        await db.replaceAllExpenses(userId, expenses);
        await db.setMeta(userId, 'cached_all', '1');
        return;
      }

      final trimmed = expenses.take(200).map((e) => e.toMap()).toList();
      await _prefs.setString(_allExpensesKey(userId), jsonEncode(trimmed));
    } catch (_) {}
  }

  List<Expense>? getCachedAllExpenses(String userId) {
    try {
      if (_db != null) {
        if (!_seededAllExpenses.contains(userId)) return null;
        final list = (_expensesByUser[userId]?.values ?? const <Expense>[])
            .toList()
          ..sort((a, b) {
            final dCmp = b.date.compareTo(a.date);
            return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
          });
        return list;
      }

      final raw = _prefs.getString(_allExpensesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Expense.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalExpense(Expense expense) async {
    final db = _db;
    if (db != null) {
      final map = _expensesByUser.putIfAbsent(expense.userId, () => {});
      map[expense.id] = expense;
      _seededAllExpenses.add(expense.userId);
      _seededMonthKeys.add(_monthSeedKey(expense.userId, expense.date));
      await db.upsertExpense(expense);
      await db.setMeta(
        expense.userId,
        'cached_ym_${ArthaLocalDb.yearMonthOf(expense.date)}',
        '1',
      );
      await db.setMeta(expense.userId, 'cached_all', '1');
      return;
    }

    // Legacy SharedPreferences fallback (test compat when _db == null)
    final monthly =
        getCachedMonthlyExpenses(expense.userId, expense.date) ?? [];
    final existingIdx = monthly.indexWhere((e) => e.id == expense.id);
    if (existingIdx >= 0) {
      monthly[existingIdx] = expense;
    } else {
      monthly.insert(0, expense);
    }
    await cacheMonthlyExpenses(expense.userId, expense.date, monthly);

    final all = getCachedAllExpenses(expense.userId) ?? [];
    final allIdx = all.indexWhere((e) => e.id == expense.id);
    if (allIdx >= 0) {
      all[allIdx] = expense;
    } else {
      all.insert(0, expense);
    }
    await cacheAllExpenses(expense.userId, all);
  }

  Future<void> removeLocalExpense(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _expensesByUser[userId]?.remove(id);
      await db.deleteExpense(id, userId);
      return;
    }

    final all = getCachedAllExpenses(userId);
    if (all != null) {
      final updated = all.where((e) => e.id != id).toList();
      await cacheAllExpenses(userId, updated);
    }
    final keys = _prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith('artha_cache_expenses_${userId}_')) {
        try {
          final raw = _prefs.getString(key);
          if (raw != null) {
            final decoded = jsonDecode(raw) as List;
            final updated = decoded
                .where((m) => (m as Map<String, dynamic>)['id'] != id)
                .toList();
            await _prefs.setString(key, jsonEncode(updated));
          }
        } catch (_) {}
      }
    }
  }

  /// Returns all expenses cached across all months and all-expenses store.
  List<Expense> getAllLocallyCachedExpenses(String userId) {
    if (_db != null) {
      final list = (_expensesByUser[userId]?.values ?? const <Expense>[])
          .toList()
        ..sort((a, b) {
          final dCmp = b.date.compareTo(a.date);
          return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
        });
      return list;
    }

    final Map<String, Expense> map = {};
    final all = getCachedAllExpenses(userId);
    if (all != null) {
      for (final e in all) {
        map[e.id] = e;
      }
    }

    final keys = _prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith('artha_cache_expenses_${userId}_')) {
        try {
          final raw = _prefs.getString(key);
          if (raw != null && raw.isNotEmpty) {
            final decoded = jsonDecode(raw) as List;
            for (final m in decoded) {
              final exp = Expense.fromMap(m as Map<String, dynamic>);
              map[exp.id] = exp;
            }
          }
        } catch (_) {}
      }
    }

    final list = map.values.toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Indexed async SQLite query used for scalable offline history pagination.
  Future<List<Expense>> queryExpensesPageAsync({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    String? searchText,
    int sortType = 0,
  }) async {
    final db = _db;
    if (db != null) {
      return db.queryExpensesPage(
        userId: userId,
        page: page,
        pageSize: pageSize,
        dateFrom: dateFrom,
        dateTo: dateTo,
        categoryIds: categoryIds,
        searchText: searchText,
        sortType: sortType,
      );
    }

    var filtered = getAllLocallyCachedExpenses(userId);
    if (dateFrom != null) {
      filtered = filtered.where((e) => !e.date.isBefore(dateFrom)).toList();
    }
    if (dateTo != null) {
      final exclusiveEnd = dateTo.add(const Duration(days: 1));
      filtered = filtered.where((e) => e.date.isBefore(exclusiveEnd)).toList();
    }
    if (categoryIds != null && categoryIds.isNotEmpty) {
      filtered =
          filtered.where((e) => categoryIds.contains(e.categoryId)).toList();
    }
    if (searchText != null && searchText.isNotEmpty) {
      final q = searchText.toLowerCase();
      filtered = filtered
          .where((e) => e.note?.toLowerCase().contains(q) ?? false)
          .toList();
    }
    switch (sortType) {
      case 1:
        filtered.sort((a, b) => a.date.compareTo(b.date));
        break;
      case 2:
        filtered.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case 3:
        filtered.sort((a, b) => a.amount.compareTo(b.amount));
        break;
      default:
        filtered.sort((a, b) => b.date.compareTo(a.date));
    }
    final from = page * pageSize;
    if (from >= filtered.length) return const [];
    final end =
        (from + pageSize < filtered.length) ? from + pageSize : filtered.length;
    return filtered.sublist(from, end);
  }

  // ===========================================================================
  // Ledger Cache
  // ===========================================================================

  String _ledgerPeopleKey(String userId) =>
      'artha_cache_ledger_people_$userId';

  String _ledgerEntriesKey(String userId) =>
      'artha_cache_ledger_entries_$userId';

  Future<void> cacheLedgerPeople(
    String userId,
    List<LedgerPerson> people,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _ledgerPeople[userId] = List<LedgerPerson>.from(people);
        await db.replaceLedgerPeople(userId, people);
        await db.setMeta(userId, 'cached_ledger_people', '1');
        return;
      }

      final jsonList = people.map((p) => p.toMap()).toList();
      await _prefs.setString(_ledgerPeopleKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<LedgerPerson>? getCachedLedgerPeople(String userId) {
    try {
      if (_db != null) {
        final list = _ledgerPeople[userId];
        return list != null ? List<LedgerPerson>.from(list) : null;
      }

      final raw = _prefs.getString(_ledgerPeopleKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => LedgerPerson.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheLedgerEntries(
    String userId,
    List<LedgerEntry> entries,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _ledgerEntries[userId] = List<LedgerEntry>.from(entries);
        await db.replaceLedgerEntries(userId, entries);
        await db.setMeta(userId, 'cached_ledger_entries', '1');
        return;
      }

      final jsonList = entries.map((e) => e.toMap()).toList();
      await _prefs.setString(_ledgerEntriesKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<LedgerEntry>? getCachedLedgerEntries(String userId) {
    try {
      if (_db != null) {
        final list = _ledgerEntries[userId];
        return list != null ? List<LedgerEntry>.from(list) : null;
      }

      final raw = _prefs.getString(_ledgerEntriesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => LedgerEntry.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalLedgerEntry(LedgerEntry entry) async {
    final db = _db;
    if (db != null) {
      final entries = List<LedgerEntry>.from(_ledgerEntries[entry.userId] ?? []);
      final idx = entries.indexWhere((e) => e.id == entry.id);
      if (idx >= 0) {
        entries[idx] = entry;
      } else {
        entries.insert(0, entry);
      }
      _ledgerEntries[entry.userId] = entries;
      await db.upsertLedgerEntry(entry);
      await db.setMeta(entry.userId, 'cached_ledger_entries', '1');
      return;
    }

    final entries = getCachedLedgerEntries(entry.userId) ?? [];
    final idx = entries.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      entries[idx] = entry;
    } else {
      entries.insert(0, entry);
    }
    await cacheLedgerEntries(entry.userId, entries);
  }

  Future<void> settleLocalLedgerEntry(
    String id,
    String userId,
    bool isSettled,
  ) async {
    final db = _db;
    if (db != null) {
      final entries = _ledgerEntries[userId];
      if (entries != null) {
        final idx = entries.indexWhere((e) => e.id == id);
        if (idx >= 0) {
          entries[idx] = entries[idx].copyWith(isSettled: isSettled);
        }
      }
      await db.settleLedgerEntry(id, userId, isSettled);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    final idx = entries.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      entries[idx] = entries[idx].copyWith(isSettled: isSettled);
      await cacheLedgerEntries(userId, entries);
    }
  }

  Future<void> settleAllLocalLedgerEntriesForPerson(
    String personId,
    String userId,
  ) async {
    final db = _db;
    if (db != null) {
      final entries = _ledgerEntries[userId];
      if (entries != null) {
        for (var i = 0; i < entries.length; i++) {
          if (entries[i].personId == personId && !entries[i].isSettled) {
            entries[i] = entries[i].copyWith(isSettled: true);
          }
        }
      }
      await db.settleAllLedgerEntriesForPerson(personId, userId);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    bool changed = false;
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].personId == personId && !entries[i].isSettled) {
        entries[i] = entries[i].copyWith(isSettled: true);
        changed = true;
      }
    }
    if (changed) {
      await cacheLedgerEntries(userId, entries);
    }
  }

  Future<void> removeLocalLedgerEntry(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _ledgerEntries[userId]?.removeWhere((e) => e.id == id);
      await db.deleteLedgerEntry(id, userId);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    entries.removeWhere((e) => e.id == id);
    await cacheLedgerEntries(userId, entries);
  }

  Future<void> saveLocalLedgerPerson(LedgerPerson person) async {
    final db = _db;
    if (db != null) {
      final people = List<LedgerPerson>.from(_ledgerPeople[person.userId] ?? []);
      final idx = people.indexWhere((p) => p.id == person.id);
      if (idx >= 0) {
        people[idx] = person;
      } else {
        people.add(person);
        people.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }
      _ledgerPeople[person.userId] = people;
      await db.upsertLedgerPerson(person);
      await db.setMeta(person.userId, 'cached_ledger_people', '1');
      return;
    }

    final people = getCachedLedgerPeople(person.userId) ?? [];
    final idx = people.indexWhere((p) => p.id == person.id);
    if (idx >= 0) {
      people[idx] = person;
    } else {
      people.add(person);
      people.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }
    await cacheLedgerPeople(person.userId, people);
  }

  Future<void> removeLocalLedgerPerson(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _ledgerPeople[userId]?.removeWhere((p) => p.id == id);
      await db.deleteLedgerPerson(id, userId);
      return;
    }

    final people = getCachedLedgerPeople(userId);
    if (people == null) return;
    people.removeWhere((p) => p.id == id);
    await cacheLedgerPeople(userId, people);
  }

  // ===========================================================================
  // Category Cache
  // ===========================================================================

  String _customCategoriesKey(String userId) =>
      'artha_cache_custom_categories_$userId';

  Future<void> cacheCustomCategories(
    String userId,
    List<CustomCategory> categories,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _customCategories[userId] = List<CustomCategory>.from(categories);
        await db.replaceCustomCategories(userId, categories);
        await db.setMeta(userId, 'cached_categories', '1');
        return;
      }

      final jsonList = categories.map((c) => c.toMap()).toList();
      await _prefs.setString(
        _customCategoriesKey(userId),
        jsonEncode(jsonList),
      );
    } catch (_) {}
  }

  List<CustomCategory>? getCachedCustomCategories(String userId) {
    try {
      if (_db != null) {
        final list = _customCategories[userId];
        return list != null ? List<CustomCategory>.from(list) : null;
      }

      final raw = _prefs.getString(_customCategoriesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => CustomCategory.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalCustomCategory(CustomCategory category) async {
    final db = _db;
    if (db != null) {
      final categories =
          List<CustomCategory>.from(_customCategories[category.userId] ?? []);
      final idx = categories.indexWhere(
        (c) =>
            c.id == category.id ||
            c.name.toLowerCase() == category.name.toLowerCase(),
      );
      if (idx >= 0) {
        categories[idx] = category;
      } else {
        categories.add(category);
      }
      _customCategories[category.userId] = categories;
      await db.upsertCustomCategory(category);
      await db.setMeta(category.userId, 'cached_categories', '1');
      return;
    }

    final categories = getCachedCustomCategories(category.userId) ?? [];
    final idx = categories.indexWhere(
      (c) =>
          c.id == category.id ||
          c.name.toLowerCase() == category.name.toLowerCase(),
    );
    if (idx >= 0) {
      categories[idx] = category;
    } else {
      categories.add(category);
    }
    await cacheCustomCategories(category.userId, categories);
  }

  Future<void> removeLocalCustomCategory(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _customCategories[userId]?.removeWhere((c) => c.id == id);
      await db.deleteCustomCategory(id, userId);
      return;
    }

    final categories = getCachedCustomCategories(userId);
    if (categories == null) return;
    categories.removeWhere((c) => c.id == id);
    await cacheCustomCategories(userId, categories);
  }

  // ===========================================================================
  // Tag Cache
  // ===========================================================================

  String _tagsKey(String userId) => 'artha_cache_tags_$userId';

  Future<void> cacheTags(String userId, List<Tag> tags) async {
    try {
      final db = _db;
      if (db != null) {
        _tags[userId] = List<Tag>.from(tags);
        await db.replaceTags(userId, tags);
        await db.setMeta(userId, 'cached_tags', '1');
        return;
      }

      final jsonList = tags.map((t) => t.toMap()).toList();
      await _prefs.setString(_tagsKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<Tag>? getCachedTags(String userId) {
    try {
      if (_db != null) {
        final list = _tags[userId];
        return list != null ? List<Tag>.from(list) : null;
      }

      final raw = _prefs.getString(_tagsKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Tag.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalTag(Tag tag) async {
    final db = _db;
    if (db != null) {
      final tags = List<Tag>.from(_tags[tag.userId] ?? []);
      final idx = tags.indexWhere(
        (t) => t.id == tag.id || t.name.toLowerCase() == tag.name.toLowerCase(),
      );
      if (idx >= 0) {
        tags[idx] = tag;
      } else {
        tags.add(tag);
        tags.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      }
      _tags[tag.userId] = tags;
      await db.upsertTag(tag);
      await db.setMeta(tag.userId, 'cached_tags', '1');
      return;
    }

    final tags = getCachedTags(tag.userId) ?? [];
    final idx = tags.indexWhere(
      (t) => t.id == tag.id || t.name.toLowerCase() == tag.name.toLowerCase(),
    );
    if (idx >= 0) {
      tags[idx] = tag;
    } else {
      tags.add(tag);
      tags.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    await cacheTags(tag.userId, tags);
  }

  Future<void> removeLocalTag(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _tags[userId]?.removeWhere((t) => t.id == id);
      await db.deleteTag(id, userId);
      return;
    }

    final tags = getCachedTags(userId);
    if (tags == null) return;
    tags.removeWhere((t) => t.id == id);
    await cacheTags(userId, tags);
  }

  // ===========================================================================
  // Recurring Expenses & Subscriptions Cache + Price Change History
  // ===========================================================================

  Future<void> cacheRecurringExpenses(
    String userId,
    List<RecurringExpense> items,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _recurringExpenses[userId] = List<RecurringExpense>.from(items);
        await db.replaceRecurringExpenses(userId, items);
        await db.setMeta(userId, 'cached_recurring', '1');
        return;
      }

      await _prefs.setString(
        'cached_recurring_expenses_$userId',
        jsonEncode(items.map((r) => r.toMap()).toList()),
      );
    } catch (_) {}
  }

  List<RecurringExpense>? getCachedRecurringExpenses(String userId) {
    try {
      if (_db != null) {
        final list = _recurringExpenses[userId];
        return list != null ? List<RecurringExpense>.from(list) : null;
      }

      final raw = _prefs.getString('cached_recurring_expenses_$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((r) => RecurringExpense.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalRecurringExpense(RecurringExpense item) async {
    final list = List<RecurringExpense>.from(
      getCachedRecurringExpenses(item.userId) ?? [],
    );
    final idx = list.indexWhere((r) => r.id == item.id);
    if (idx >= 0) {
      list[idx] = item;
    } else {
      list.add(item);
      list.sort((a, b) => a.nextDate.compareTo(b.nextDate));
    }
    final db = _db;
    if (db != null) {
      _recurringExpenses[item.userId] = list;
      await db.upsertRecurringExpense(item);
      await db.setMeta(item.userId, 'cached_recurring', '1');
      return;
    }
    await cacheRecurringExpenses(item.userId, list);
  }

  Future<void> removeLocalRecurringExpense(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _recurringExpenses[userId]?.removeWhere((r) => r.id == id);
      await db.deleteRecurringExpense(id, userId);
      return;
    }
    final list = getCachedRecurringExpenses(userId);
    if (list == null) return;
    list.removeWhere((r) => r.id == id);
    await cacheRecurringExpenses(userId, list);
  }

  Future<void> cacheSubscriptions(
    String userId,
    List<Subscription> items,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _subscriptions[userId] = List<Subscription>.from(items);
        await db.replaceSubscriptions(userId, items);
        await db.setMeta(userId, 'cached_subscriptions', '1');
        _subscriptionPriceChanges[userId] =
            await db.getSubscriptionPriceChanges(userId);
        return;
      }

      await _prefs.setString(
        'cached_subscriptions_$userId',
        jsonEncode(items.map((s) => s.toMap()).toList()),
      );
    } catch (_) {}
  }

  List<Subscription>? getCachedSubscriptions(String userId) {
    try {
      if (_db != null) {
        final list = _subscriptions[userId];
        return list != null ? List<Subscription>.from(list) : null;
      }

      final raw = _prefs.getString('cached_subscriptions_$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((s) => Subscription.fromMap(Map<String, dynamic>.from(s as Map)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalSubscription(
    Subscription sub, {
    Money? explicitPreviousAmount,
  }) async {
    final db = _db;
    if (db != null) {
      final list = List<Subscription>.from(_subscriptions[sub.userId] ?? []);
      final idx = list.indexWhere((s) => s.id == sub.id);
      if (idx >= 0) {
        list[idx] = sub;
      } else {
        list.add(sub);
      }
      list.sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));
      _subscriptions[sub.userId] = list;
      await db.upsertSubscription(
        sub,
        explicitPreviousAmount: explicitPreviousAmount,
      );
      await db.setMeta(sub.userId, 'cached_subscriptions', '1');
      _subscriptionPriceChanges[sub.userId] =
          await db.getSubscriptionPriceChanges(sub.userId);
      return;
    }

    final list = getCachedSubscriptions(sub.userId) ?? [];
    final idx = list.indexWhere((s) => s.id == sub.id);
    if (idx >= 0) {
      list[idx] = sub;
    } else {
      list.add(sub);
    }
    await cacheSubscriptions(sub.userId, list);
  }

  Map<String, ({Money previousAmount, DateTime? changedAt})>
      getSubscriptionPriceChanges(String userId) {
    return _subscriptionPriceChanges[userId] ?? const {};
  }

  // ===========================================================================
  // Offline Mutation Queue (FIFO)
  // ===========================================================================

  OfflineMutation _mutationFromSqlRow(Map<String, Object?> row) =>
      OfflineMutation(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        action: OfflineAction.values.byName(row['action'] as String),
        payload: Map<String, dynamic>.from(
          jsonDecode(row['payload_json'] as String) as Map,
        ),
        createdAt: DateTime.parse(row['created_at'] as String),
      );

  FailedMutation _failedFromSqlRow(Map<String, Object?> row) =>
      FailedMutation(
        mutation: _mutationFromSqlRow(row),
        errorMessage: row['error_message'] as String? ?? 'Unknown sync error',
        failedAt: DateTime.tryParse(row['failed_at'] as String? ?? '') ??
            DateTime.now(),
      );

  List<OfflineMutation> getPendingMutations(String userId) {
    try {
      if (_db != null) {
        return _queueCache.where((m) => m.userId == userId).toList();
      }

      final raw = _prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => OfflineMutation.fromMap(m as Map<String, dynamic>))
          .where((m) => m.userId == userId)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Computes the coalesced queue after appending [incoming] and returns both
  /// the next ordered queue and the IDs of any superseded mutations to delete.
  static ({List<OfflineMutation> queue, List<String> removedIds})
      coalesceQueue(
    List<OfflineMutation> existing,
    OfflineMutation incoming,
  ) {
    final removedIds = <String>[];
    final next = <OfflineMutation>[];
    var effective = incoming;

    String? entityId(OfflineMutation m) => m.payload['id'] as String?;

    bool sameUser(OfflineMutation m) => m.userId == incoming.userId;

    Map<String, dynamic> preserveBaseUpdatedAt(
      Map<String, dynamic> prev,
      Map<String, dynamic> curr,
    ) {
      final merged = Map<String, dynamic>.from(curr);
      if (prev.containsKey('base_updated_at') &&
          prev['base_updated_at'] != null) {
        merged['base_updated_at'] = prev['base_updated_at'];
      } else if (prev.containsKey('updated_at') &&
          prev['updated_at'] != null &&
          !merged.containsKey('base_updated_at')) {
        merged['base_updated_at'] = prev['updated_at'];
      }
      return merged;
    }

    final incomingId = entityId(incoming);
    final incomingPersonId = incoming.payload['personId'] as String?;

    for (final m in existing) {
      if (!sameUser(m) || m.id == incoming.id) {
        if (m.id == incoming.id) {
          removedIds.add(m.id);
          continue;
        }
        next.add(m);
        continue;
      }

      final mId = entityId(m);
      var drop = false;

      switch (incoming.action) {
        case OfflineAction.deleteExpense:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertExpense ||
                  m.action == OfflineAction.updateExpense ||
                  m.action == OfflineAction.deleteExpense)) {
            drop = true;
          }
          break;
        case OfflineAction.updateExpense:
          if (incomingId != null && mId == incomingId) {
            if (m.action == OfflineAction.insertExpense) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.insertExpense,
                payload: Map<String, dynamic>.from(incoming.payload)
                  ..remove('base_updated_at'),
                createdAt: m.createdAt,
              );
              drop = true;
            } else if (m.action == OfflineAction.updateExpense) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.updateExpense,
                payload: preserveBaseUpdatedAt(m.payload, effective.payload),
                createdAt: incoming.createdAt,
              );
              drop = true;
            }
          }
          break;
        case OfflineAction.insertExpense:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertExpense ||
                  m.action == OfflineAction.updateExpense)) {
            drop = true;
          }
          break;

        case OfflineAction.deleteLedgerEntry:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertLedgerEntry ||
                  m.action == OfflineAction.updateLedgerEntry ||
                  m.action == OfflineAction.settleLedgerEntry ||
                  m.action == OfflineAction.deleteLedgerEntry)) {
            drop = true;
          }
          break;
        case OfflineAction.updateLedgerEntry:
          if (incomingId != null && mId == incomingId) {
            if (m.action == OfflineAction.insertLedgerEntry) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.insertLedgerEntry,
                payload: Map<String, dynamic>.from(incoming.payload)
                  ..remove('base_updated_at'),
                createdAt: m.createdAt,
              );
              drop = true;
            } else if (m.action == OfflineAction.updateLedgerEntry) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.updateLedgerEntry,
                payload: preserveBaseUpdatedAt(m.payload, effective.payload),
                createdAt: incoming.createdAt,
              );
              drop = true;
            } else if (m.action == OfflineAction.settleLedgerEntry) {
              drop = true;
            }
          }
          break;
        case OfflineAction.settleLedgerEntry:
          if (incomingId != null && mId == incomingId) {
            final isSettled = incoming.payload['isSettled'] as bool? ?? true;
            if (m.action == OfflineAction.insertLedgerEntry ||
                m.action == OfflineAction.updateLedgerEntry) {
              final mergedPayload = Map<String, dynamic>.from(m.payload)
                ..['is_settled'] = isSettled;
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: m.action,
                payload: mergedPayload,
                createdAt: m.createdAt,
              );
              drop = true;
            } else if (m.action == OfflineAction.settleLedgerEntry) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.settleLedgerEntry,
                payload: preserveBaseUpdatedAt(m.payload, effective.payload),
                createdAt: incoming.createdAt,
              );
              drop = true;
            }
          }
          break;
        case OfflineAction.settleAllLedgerEntriesForPerson:
          if (incomingPersonId != null &&
              m.action == OfflineAction.settleAllLedgerEntriesForPerson &&
              m.payload['personId'] == incomingPersonId) {
            drop = true;
          }
          break;
        case OfflineAction.insertLedgerEntry:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertLedgerEntry ||
                  m.action == OfflineAction.updateLedgerEntry)) {
            drop = true;
          }
          break;

        case OfflineAction.deleteLedgerPerson:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertLedgerPerson ||
                  m.action == OfflineAction.updateLedgerPerson ||
                  m.action == OfflineAction.deleteLedgerPerson)) {
            drop = true;
          }
          break;
        case OfflineAction.updateLedgerPerson:
          if (incomingId != null && mId == incomingId) {
            if (m.action == OfflineAction.insertLedgerPerson) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.insertLedgerPerson,
                payload: Map<String, dynamic>.from(incoming.payload)
                  ..remove('base_updated_at'),
                createdAt: m.createdAt,
              );
              drop = true;
            } else if (m.action == OfflineAction.updateLedgerPerson) {
              effective = OfflineMutation(
                id: incoming.id,
                userId: incoming.userId,
                action: OfflineAction.updateLedgerPerson,
                payload: preserveBaseUpdatedAt(m.payload, effective.payload),
                createdAt: incoming.createdAt,
              );
              drop = true;
            }
          }
          break;
        case OfflineAction.insertLedgerPerson:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertLedgerPerson ||
                  m.action == OfflineAction.updateLedgerPerson)) {
            drop = true;
          }
          break;

        case OfflineAction.deleteCategory:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertCategory ||
                  m.action == OfflineAction.deleteCategory)) {
            drop = true;
          }
          break;
        case OfflineAction.insertCategory:
          if (incomingId != null &&
              mId == incomingId &&
              m.action == OfflineAction.insertCategory) {
            drop = true;
          }
          break;

        case OfflineAction.deleteTag:
          if (incomingId != null &&
              mId == incomingId &&
              (m.action == OfflineAction.insertTag ||
                  m.action == OfflineAction.deleteTag)) {
            drop = true;
          }
          break;
        case OfflineAction.insertTag:
          if (incomingId != null &&
              mId == incomingId &&
              m.action == OfflineAction.insertTag) {
            drop = true;
          }
          break;
      }

      if (drop) {
        removedIds.add(m.id);
      } else {
        next.add(m);
      }
    }

    next.add(effective);
    next.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return (queue: next, removedIds: removedIds);
  }

  Future<void> enqueueMutation(OfflineMutation mutation) async {
    try {
      final db = _db;
      if (db != null) {
        final result = coalesceQueue(_queueCache, mutation);
        final persisted = result.queue.firstWhere(
          (m) => m.id == mutation.id,
          orElse: () => mutation,
        );
        await db.transaction((txn) async {
          for (final oldId in result.removedIds) {
            await txn.delete(
              'offline_queue',
              where: 'id = ?',
              whereArgs: [oldId],
            );
          }
          await txn.insert(
            'offline_queue',
            {
              'id': persisted.id,
              'user_id': persisted.userId,
              'action': persisted.action.name,
              'payload_json': jsonEncode(persisted.payload),
              'created_at': persisted.createdAt.toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
        _queueCache = result.queue;
        return;
      }

      final raw = _prefs.getString(_queueKey);
      final List<dynamic> current =
          (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List) : [];
      final existing = current
          .map((m) => OfflineMutation.fromMap(Map<String, dynamic>.from(m as Map)))
          .toList();
      final result = coalesceQueue(existing, mutation);
      await _prefs.setString(
        _queueKey,
        jsonEncode(result.queue.map((m) => m.toMap()).toList()),
      );
    } catch (e) {
      throw OfflineQueueException(
        'Could not save your change to the offline queue. Please free device storage and try again.',
        e,
      );
    }
  }

  Future<void> removeMutation(String mutationId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.deleteQueueRow(mutationId);
        _queueCache = _queueCache.where((m) => m.id != mutationId).toList();
        return;
      }

      final raw = _prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['id'] == mutationId);
      await _prefs.setString(_queueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException('Could not update the offline sync queue.', e);
    }
  }

  Future<void> clearMutations(String userId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.clearQueueForUser(userId);
        _queueCache = _queueCache.where((m) => m.userId != userId).toList();
        return;
      }

      final raw = _prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['userId'] == userId);
      await _prefs.setString(_queueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException('Could not clear the offline sync queue.', e);
    }
  }

  int getPendingCount(String userId) {
    return getPendingMutations(userId).length;
  }

  // ===========================================================================
  // Dead-Letter Vault (Failed Non-Network Mutations) & Last-Synced Tracking
  // ===========================================================================

  List<FailedMutation> getFailedMutations(String userId) {
    try {
      if (_db != null) {
        return _failedCache
            .where((f) => f.mutation.userId == userId)
            .toList();
      }

      final raw = _prefs.getString(_failedQueueKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map(
            (m) => FailedMutation.fromMap(Map<String, dynamic>.from(m as Map)),
          )
          .where((f) => f.mutation.userId == userId)
          .toList();
    } catch (_) {
      return [];
    }
  }

  int getFailedCount(String userId) => getFailedMutations(userId).length;

  Future<void> recordFailedMutation(
    OfflineMutation mutation,
    String errorMessage,
  ) async {
    try {
      final now = DateTime.now();
      final db = _db;
      if (db != null) {
        final next = FailedMutation(
          mutation: mutation,
          errorMessage: errorMessage,
          failedAt: now,
        );
        await db.upsertFailedRow(
          id: mutation.id,
          userId: mutation.userId,
          action: mutation.action.name,
          payload: mutation.payload,
          createdAt: mutation.createdAt,
          errorMessage: errorMessage,
          failedAt: now,
        );
        _failedCache = [
          next,
          ..._failedCache.where((f) => f.mutation.id != mutation.id),
        ];
        return;
      }

      final raw = _prefs.getString(_failedQueueKey);
      final List<dynamic> current =
          (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List) : [];
      current.removeWhere((m) {
        final mut = m['mutation'] as Map?;
        return mut != null && mut['id'] == mutation.id;
      });
      current.add(
        FailedMutation(
          mutation: mutation,
          errorMessage: errorMessage,
          failedAt: now,
        ).toMap(),
      );
      await _prefs.setString(_failedQueueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException(
        'Could not record failed sync item locally.',
        e,
      );
    }
  }

  Future<void> removeFailedMutation(String mutationId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.deleteFailedRow(mutationId);
        _failedCache = _failedCache
            .where((f) => f.mutation.id != mutationId)
            .toList();
        return;
      }

      final raw = _prefs.getString(_failedQueueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) {
        final mut = m['mutation'] as Map?;
        return mut != null && mut['id'] == mutationId;
      });
      await _prefs.setString(_failedQueueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException(
        'Could not remove failed sync item locally.',
        e,
      );
    }
  }

  DateTime? getLastSyncedAt(String userId) {
    if (_db != null) {
      return _lastSyncedAt[userId];
    }
    final raw = _prefs.getString(_lastSyncedKey(userId));
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastSyncedAt(String userId, DateTime timestamp) async {
    final db = _db;
    if (db != null) {
      _lastSyncedAt[userId] = timestamp;
      await db.setMeta(
        userId,
        'last_synced_at',
        timestamp.toIso8601String(),
      );
      return;
    }
    await _prefs.setString(_lastSyncedKey(userId), timestamp.toIso8601String());
  }
}
