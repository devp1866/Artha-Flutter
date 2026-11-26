import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/tags/models/tag.dart';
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
            Map<String, dynamic>.from(map['mutation'] as Map)),
        errorMessage: map['errorMessage'] as String? ?? 'Unknown sync error',
        failedAt: DateTime.tryParse(map['failedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

final offlineCacheServiceProvider = Provider<OfflineCacheService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return OfflineCacheService(prefs);
});

class OfflineCacheService {
  final SharedPreferences _prefs;

  OfflineCacheService(this._prefs);

  static const _queueKey = 'artha_offline_mutation_queue';
  static const _failedQueueKey = 'artha_offline_failed_mutation_queue';
  static String _lastSyncedKey(String userId) =>
      'artha_last_synced_at_$userId';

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
      final jsonList = expenses.map((e) => e.toMap()).toList();
      await _prefs.setString(
        _monthlyExpensesKey(userId, month),
        jsonEncode(jsonList),
      );
    } catch (_) {}
  }

  List<Expense>? getCachedMonthlyExpenses(String userId, DateTime month) {
    try {
      final raw = _prefs.getString(_monthlyExpensesKey(userId, month));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded.map((m) => Expense.fromMap(m as Map<String, dynamic>)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheAllExpenses(String userId, List<Expense> expenses) async {
    try {
      // Store most recent 200 expenses locally for rapid history viewing
      final trimmed = expenses.take(200).map((e) => e.toMap()).toList();
      await _prefs.setString(_allExpensesKey(userId), jsonEncode(trimmed));
    } catch (_) {}
  }

  List<Expense>? getCachedAllExpenses(String userId) {
    try {
      final raw = _prefs.getString(_allExpensesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded.map((m) => Expense.fromMap(m as Map<String, dynamic>)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalExpense(Expense expense) async {
    // 1. Update in monthly cache
    final monthly = getCachedMonthlyExpenses(expense.userId, expense.date) ?? [];
    final existingIdx = monthly.indexWhere((e) => e.id == expense.id);
    if (existingIdx >= 0) {
      monthly[existingIdx] = expense;
    } else {
      monthly.insert(0, expense);
    }
    await cacheMonthlyExpenses(expense.userId, expense.date, monthly);

    // 2. Update in all expenses cache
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
    final all = getCachedAllExpenses(userId);
    if (all != null) {
      final updated = all.where((e) => e.id != id).toList();
      await cacheAllExpenses(userId, updated);
    }
    // Also remove from all cached months in memory/prefs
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
    final Map<String, Expense> map = {};

    // 1. All expenses cache
    final all = getCachedAllExpenses(userId);
    if (all != null) {
      for (final e in all) {
        map[e.id] = e;
      }
    }

    // 2. All monthly caches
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
      final jsonList = people.map((p) => p.toMap()).toList();
      await _prefs.setString(_ledgerPeopleKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<LedgerPerson>? getCachedLedgerPeople(String userId) {
    try {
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
      final jsonList = entries.map((e) => e.toMap()).toList();
      await _prefs.setString(_ledgerEntriesKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<LedgerEntry>? getCachedLedgerEntries(String userId) {
    try {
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
    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    entries.removeWhere((e) => e.id == id);
    await cacheLedgerEntries(userId, entries);
  }

  Future<void> saveLocalLedgerPerson(LedgerPerson person) async {
    final people = getCachedLedgerPeople(person.userId) ?? [];
    final idx = people.indexWhere((p) => p.id == person.id);
    if (idx >= 0) {
      people[idx] = person;
    } else {
      people.add(person);
      people.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    await cacheLedgerPeople(person.userId, people);
  }

  Future<void> removeLocalLedgerPerson(String id, String userId) async {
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
      final jsonList = categories.map((c) => c.toMap()).toList();
      await _prefs.setString(
          _customCategoriesKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<CustomCategory>? getCachedCustomCategories(String userId) {
    try {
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
    final categories = getCachedCustomCategories(category.userId) ?? [];
    final idx = categories.indexWhere((c) =>
        c.id == category.id ||
        c.name.toLowerCase() == category.name.toLowerCase());
    if (idx >= 0) {
      categories[idx] = category;
    } else {
      categories.add(category);
    }
    await cacheCustomCategories(category.userId, categories);
  }

  Future<void> removeLocalCustomCategory(String id, String userId) async {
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
      final jsonList = tags.map((t) => t.toMap()).toList();
      await _prefs.setString(_tagsKey(userId), jsonEncode(jsonList));
    } catch (_) {}
  }

  List<Tag>? getCachedTags(String userId) {
    try {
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
    final tags = getCachedTags(tag.userId) ?? [];
    final idx = tags.indexWhere((t) =>
        t.id == tag.id || t.name.toLowerCase() == tag.name.toLowerCase());
    if (idx >= 0) {
      tags[idx] = tag;
    } else {
      tags.add(tag);
      tags.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    await cacheTags(tag.userId, tags);
  }

  Future<void> removeLocalTag(String id, String userId) async {
    final tags = getCachedTags(userId);
    if (tags == null) return;
    tags.removeWhere((t) => t.id == id);
    await cacheTags(userId, tags);
  }

  // ===========================================================================
  // Offline Mutation Queue (FIFO)
  // ===========================================================================

  List<OfflineMutation> getPendingMutations(String userId) {
    try {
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

  Future<void> enqueueMutation(OfflineMutation mutation) async {
    try {
      final raw = _prefs.getString(_queueKey);
      final List<dynamic> current =
          (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List) : [];
      current.add(mutation.toMap());
      await _prefs.setString(_queueKey, jsonEncode(current));
    } catch (_) {}
  }

  Future<void> removeMutation(String mutationId) async {
    try {
      final raw = _prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['id'] == mutationId);
      await _prefs.setString(_queueKey, jsonEncode(current));
    } catch (_) {}
  }

  Future<void> clearMutations(String userId) async {
    try {
      final raw = _prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['userId'] == userId);
      await _prefs.setString(_queueKey, jsonEncode(current));
    } catch (_) {}
  }

  int getPendingCount(String userId) {
    return getPendingMutations(userId).length;
  }

  // ===========================================================================
  // Dead-Letter Vault (Failed Non-Network Mutations) & Last-Synced Tracking
  // ===========================================================================

  List<FailedMutation> getFailedMutations(String userId) {
    try {
      final raw = _prefs.getString(_failedQueueKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => FailedMutation.fromMap(Map<String, dynamic>.from(m as Map)))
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
          failedAt: DateTime.now(),
        ).toMap(),
      );
      await _prefs.setString(_failedQueueKey, jsonEncode(current));
    } catch (_) {}
  }

  Future<void> removeFailedMutation(String mutationId) async {
    try {
      final raw = _prefs.getString(_failedQueueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) {
        final mut = m['mutation'] as Map?;
        return mut != null && mut['id'] == mutationId;
      });
      await _prefs.setString(_failedQueueKey, jsonEncode(current));
    } catch (_) {}
  }

  DateTime? getLastSyncedAt(String userId) {
    final raw = _prefs.getString(_lastSyncedKey(userId));
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastSyncedAt(String userId, DateTime timestamp) async {
    await _prefs.setString(
        _lastSyncedKey(userId), timestamp.toIso8601String());
  }
}
