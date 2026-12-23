import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../demo/demo_mode_service.dart';
import '../../demo/demo_repositories.dart';
import '../models/expense.dart';

/// Thrown when the device has no internet connection.
class OfflineException implements Exception {
  const OfflineException();
  @override
  String toString() =>
      'No internet connection. Please check your network and try again.';
}

// =============================================================================
// Repository
// =============================================================================

class ExpenseRepository implements IExpenseRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;
  final Future<int> Function()? _onScheduleSync;
  final void Function(String message)? _onQueueError;

  ExpenseRepository(
    this._client, [
    this._cache,
    this._onScheduleSync,
    this._onQueueError,
  ]);

  /// Fetch all expenses for [userId] in the given [month] using `.range()` paging.
  @override
  Future<List<Expense>> fetchMonth({
    required String userId,
    required DateTime month,
  }) async {
    final cached = _cache?.getCachedMonthlyExpenses(userId, month);

    try {
      final start = DateTime(month.year, month.month, 1);
      final end = DateTime(month.year, month.month + 1, 1);

      final remote = await fetchAllPaged<Expense>(
        idOf: (e) => e.id,
        fetchPage: (from, to) async {
          dynamic rows;
          try {
            rows = await _client
                .from('expenses')
                .select('*, tags(*)')
                .eq('user_id', userId)
                .gte('expense_date', _fmt(start))
                .lt('expense_date', _fmt(end))
                .order('expense_date', ascending: false)
                .order('id', ascending: false)
                .range(from, to)
                .timeout(const Duration(seconds: 8));
          } catch (_) {
            rows = await _client
                .from('expenses')
                .select()
                .eq('user_id', userId)
                .gte('expense_date', _fmt(start))
                .lt('expense_date', _fmt(end))
                .order('expense_date', ascending: false)
                .order('id', ascending: false)
                .range(from, to)
                .timeout(const Duration(seconds: 8));
          }
          return (rows as List)
              .map((r) => Expense.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );

      final merged = _mergePendingExpenses(userId, remote, month: month);
      await _cache?.cacheMonthlyExpenses(userId, month, merged);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingExpenses(userId, cached, month: month);
      }
      return _mergePendingExpenses(userId, <Expense>[], month: month);
    }
  }

  /// Fetch all expenses for [userId] across every PostgREST page (no 1,000-row cap).
  @override
  Future<List<Expense>> fetchAll({required String userId}) async {
    final cached = _cache?.getCachedAllExpenses(userId);

    try {
      final remote = await fetchAllPaged<Expense>(
        idOf: (e) => e.id,
        fetchPage: (from, to) async {
          dynamic rows;
          try {
            rows = await _client
                .from('expenses')
                .select('*, tags(*)')
                .eq('user_id', userId)
                .order('expense_date', ascending: false)
                .order('id', ascending: false)
                .range(from, to)
                .timeout(const Duration(seconds: 8));
          } catch (_) {
            rows = await _client
                .from('expenses')
                .select()
                .eq('user_id', userId)
                .order('expense_date', ascending: false)
                .order('id', ascending: false)
                .range(from, to)
                .timeout(const Duration(seconds: 8));
          }
          return (rows as List)
              .map((r) => Expense.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );

      final merged = _mergePendingExpenses(userId, remote);
      await _cache?.cacheAllExpenses(userId, merged);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingExpenses(userId, cached);
      }
      return _mergePendingExpenses(userId, <Expense>[]);
    }
  }

  List<Expense> _mergePendingExpenses(
    String userId,
    List<Expense> base, {
    DateTime? month,
  }) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<Expense>.from(base);

    for (final m in mutations) {
      if (m.action == OfflineAction.insertExpense) {
        final expense = Expense.fromMap(m.payload);
        if (month == null ||
            (expense.date.year == month.year &&
                expense.date.month == month.month)) {
          final existingIdx = list.indexWhere((e) => e.id == expense.id);
          if (existingIdx >= 0) {
            list[existingIdx] = expense;
          } else {
            list.insert(0, expense);
          }
        }
      } else if (m.action == OfflineAction.updateExpense) {
        final expense = Expense.fromMap(m.payload);
        final idx = list.indexWhere((e) => e.id == expense.id);
        if (idx >= 0) {
          list[idx] = expense;
        } else if (month == null ||
            (expense.date.year == month.year &&
                expense.date.month == month.month)) {
          list.insert(0, expense);
        }
      } else if (m.action == OfflineAction.deleteExpense) {
        final id = m.payload['id'] as String;
        list.removeWhere((e) => e.id == id);
      }
    }

    list.sort((a, b) {
      final dCmp = b.date.compareTo(a.date);
      return dCmp != 0 ? dCmp : b.id.compareTo(a.id);
    });
    return list;
  }

  /// Fetch expenses for [userId] within an inclusive date range (paged).
  @override
  Future<List<Expense>> fetchForRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) async {
    return fetchAllPaged<Expense>(
      idOf: (e) => e.id,
      fetchPage: (rangeFrom, rangeTo) async {
        dynamic rows;
        try {
          rows = await _client
              .from('expenses')
              .select('*, tags(*)')
              .eq('user_id', userId)
              .gte('expense_date', _fmt(from))
              .lte('expense_date', _fmt(to))
              .order('expense_date', ascending: false)
              .order('id', ascending: false)
              .range(rangeFrom, rangeTo);
        } catch (_) {
          rows = await _client
              .from('expenses')
              .select()
              .eq('user_id', userId)
              .gte('expense_date', _fmt(from))
              .lte('expense_date', _fmt(to))
              .order('expense_date', ascending: false)
              .order('id', ascending: false)
              .range(rangeFrom, rangeTo);
        }
        return (rows as List)
            .map((r) => Expense.fromMap(Map<String, dynamic>.from(r as Map)))
            .toList();
      },
    );
  }

  /// Fetch a single page of expenses with optional server-side filters.
  /// [page] is 0-indexed. Returns empty list when no more data.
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
    int sortType = 0, // 0: newest, 1: oldest, 2: amountHighToLow, 3: amountLowToHigh
  }) async {
    final from = page * pageSize;
    final to = from + pageSize - 1;

    var query = _client
        .from('expenses')
        .select('*, tags(*)')
        .eq('user_id', userId);

    if (dateFrom != null) {
      query = query.gte('expense_date', _fmt(dateFrom));
    }
    if (dateTo != null) {
      final exclusiveEnd = dateTo.add(const Duration(days: 1));
      query = query.lt('expense_date', _fmt(exclusiveEnd));
    }
    if (categoryIds != null && categoryIds.isNotEmpty) {
      query = query.inFilter('category_id', categoryIds);
    }
    if (searchText != null && searchText.isNotEmpty) {
      query = query.ilike('note', '%$searchText%');
    }

    PostgrestTransformBuilder transformQuery;
    if (sortType == 1) {
      transformQuery = query
          .order('expense_date', ascending: true)
          .order('created_at', ascending: true)
          .order('id', ascending: true);
    } else if (sortType == 2) {
      transformQuery = query
          .order('amount', ascending: false)
          .order('expense_date', ascending: false)
          .order('id', ascending: false);
    } else if (sortType == 3) {
      transformQuery = query
          .order('amount', ascending: true)
          .order('expense_date', ascending: false)
          .order('id', ascending: false);
    } else {
      transformQuery = query
          .order('expense_date', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: false);
    }

    try {
      dynamic rows;
      try {
        rows = await transformQuery
            .range(from, to)
            .timeout(const Duration(seconds: 6));
      } catch (_) {
        var fallbackFilter = _client
            .from('expenses')
            .select()
            .eq('user_id', userId);
        if (dateFrom != null) {
          fallbackFilter = fallbackFilter.gte('expense_date', _fmt(dateFrom));
        }
        if (dateTo != null) {
          final exclusiveEnd = dateTo.add(const Duration(days: 1));
          fallbackFilter = fallbackFilter.lt('expense_date', _fmt(exclusiveEnd));
        }
        if (categoryIds != null && categoryIds.isNotEmpty) {
          fallbackFilter = fallbackFilter.inFilter('category_id', categoryIds);
        }
        if (searchText != null && searchText.isNotEmpty) {
          fallbackFilter = fallbackFilter.ilike('note', '%$searchText%');
        }
        PostgrestTransformBuilder fallbackTransform;
        if (sortType == 1) {
          fallbackTransform = fallbackFilter
              .order('expense_date', ascending: true)
              .order('created_at', ascending: true)
              .order('id', ascending: true);
        } else if (sortType == 2) {
          fallbackTransform = fallbackFilter
              .order('amount', ascending: false)
              .order('expense_date', ascending: false)
              .order('id', ascending: false);
        } else if (sortType == 3) {
          fallbackTransform = fallbackFilter
              .order('amount', ascending: true)
              .order('expense_date', ascending: false)
              .order('id', ascending: false);
        } else {
          fallbackTransform = fallbackFilter
              .order('expense_date', ascending: false)
              .order('created_at', ascending: false)
              .order('id', ascending: false);
        }
        rows = await fallbackTransform
            .range(from, to)
            .timeout(const Duration(seconds: 6));
      }

      var expenses = (rows as List)
          .map((r) => Expense.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();

      if (tagIds != null && tagIds.isNotEmpty) {
        expenses = expenses
            .where((e) => e.tags.any((t) => tagIds.contains(t.id)))
            .toList();
        return expenses;
      }

      if (page == 0 &&
          dateFrom == null &&
          dateTo == null &&
          (categoryIds == null || categoryIds.isEmpty) &&
          (searchText == null || searchText.isEmpty) &&
          sortType == 0) {
        expenses = _mergePendingExpenses(userId, expenses);
        final existingAll = _cache?.getCachedAllExpenses(userId) ?? [];
        final map = {for (final e in existingAll) e.id: e};
        for (final e in expenses) {
          map[e.id] = e;
        }
        await _cache?.cacheAllExpenses(userId, map.values.toList());
      }

      return expenses;
    } catch (_) {
      final cache = _cache;
      final pending = cache?.getPendingMutations(userId) ?? const [];
      if (pending.isEmpty &&
          (tagIds == null || tagIds.isEmpty) &&
          cache != null) {
        return cache.queryExpensesPageAsync(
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

      final all = _cache?.getAllLocallyCachedExpenses(userId) ?? <Expense>[];
      final merged = _mergePendingExpenses(userId, all);

      var filtered = merged;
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
      if (tagIds != null && tagIds.isNotEmpty) {
        filtered = filtered
            .where((e) => e.tags.any((t) => tagIds.contains(t.id)))
            .toList();
      }
      if (searchText != null && searchText.isNotEmpty) {
        final q = searchText.toLowerCase();
        filtered = filtered
            .where((e) => e.note?.toLowerCase().contains(q) ?? false)
            .toList();
      }

      if (sortType == 1) {
        filtered.sort((a, b) => a.date.compareTo(b.date));
      } else if (sortType == 2) {
        filtered.sort((a, b) => b.amount.compareTo(a.amount));
      } else if (sortType == 3) {
        filtered.sort((a, b) => a.amount.compareTo(b.amount));
      } else {
        filtered.sort((a, b) => b.date.compareTo(a.date));
      }

      if (from >= filtered.length) return <Expense>[];
      final end = (to + 1 < filtered.length) ? to + 1 : filtered.length;
      return filtered.sublist(from, end);
    }
  }

  /// Local-first insert: persists locally + enqueues mutation immediately, then
  /// syncs in the background so UI never blocks on network latency.
  @override
  Future<Expense> insert(Expense expense) async {
    final effectiveExpense = expense.id.isEmpty
        ? expense.copyWith(id: const Uuid().v4())
        : expense;

    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalExpense(effectiveExpense),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: effectiveExpense.userId,
        action: OfflineAction.insertExpense,
        payload: effectiveExpense.toMap(),
        createdAt: DateTime.now(),
      ),
    );
    return effectiveExpense;
  }

  /// Bulk insert a list of expenses efficiently in batches.
  @override
  Future<void> bulkInsert(List<Expense> expenses) async {
    const batchSize = 500;
    for (var i = 0; i < expenses.length; i += batchSize) {
      final end =
          (i + batchSize < expenses.length) ? i + batchSize : expenses.length;
      final batch = expenses.sublist(i, end);
      final insertData = batch.map((e) => e.toInsertMap()).toList();
      await _client.from('expenses').insert(insertData);
    }
  }

  /// Local-first update: preserves `base_updated_at` for two-device conflict
  /// checks and replaces tags atomically during background sync.
  @override
  Future<Expense> update(Expense expense) async {
    final baseUpdatedAt = expense.updatedAt ??
        _cache
            ?.getAllLocallyCachedExpenses(expense.userId)
            .where((e) => e.id == expense.id)
            .firstOrNull
            ?.updatedAt;

    final payload = Map<String, dynamic>.from(expense.toMap());
    if (baseUpdatedAt != null) {
      payload['base_updated_at'] = baseUpdatedAt;
    }

    await _persistAndQueue(
      localWrite: () => _cache?.saveLocalExpense(expense),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: expense.userId,
        action: OfflineAction.updateExpense,
        payload: payload,
        createdAt: DateTime.now(),
      ),
    );
    return expense;
  }

  /// Local-first delete: immediately removes locally and enqueues a delete
  /// mutation that supersedes any pending insert/update for the same [id].
  @override
  Future<void> delete(String id, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid == null) {
      await _client
          .from('expenses')
          .delete()
          .eq('id', id)
          .timeout(const Duration(seconds: 6));
      return;
    }

    await _persistAndQueue(
      localWrite: () => _cache?.removeLocalExpense(id, uid),
      mutation: OfflineMutation(
        id: const Uuid().v4(),
        userId: uid,
        action: OfflineAction.deleteExpense,
        payload: {'id': id},
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _persistAndQueue({
    required Future<void>? Function() localWrite,
    required OfflineMutation mutation,
  }) async {
    final cache = _cache;
    if (cache == null) {
      throw const OfflineQueueException(
        'Offline storage is unavailable. Your change was not saved.',
      );
    }

    try {
      await localWrite();
      await cache.enqueueMutation(mutation);
    } on OfflineQueueException catch (e) {
      _onQueueError?.call(e.message);
      rethrow;
    }

    unawaited(_onScheduleSync?.call());
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

// =============================================================================
// Providers
// =============================================================================

final expenseDataVersionProvider = StateProvider<int>((ref) => 0);

final expenseRepositoryProvider = Provider<IExpenseRepository>((ref) {
  final demoDb = ref.watch(demoLocalDbProvider);
  if (demoDb != null) return DemoExpenseRepository(demoDb);
  final client = ref.watch(supabaseClientProvider);
  final cache = ref.watch(offlineCacheServiceProvider);
  return ExpenseRepository(
    client,
    cache,
    () => ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
    (msg) => ref.read(offlineSyncServiceProvider.notifier).reportError(msg),
  );
});

// ---------------------------------------------------------------------------
// Current-month expenses
// ---------------------------------------------------------------------------

final currentMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

final monthlyExpensesProvider =
    FutureProvider.autoDispose<List<Expense>>((ref) async {
  final repo = ref.watch(expenseRepositoryProvider);
  final isDemo = ref.watch(demoModeActiveProvider);
  final userId = isDemo
      ? demoUserId
      : ref.watch(supabaseClientProvider).auth.currentUser?.id;
  if (userId == null) return [];

  final month = ref.watch(currentMonthProvider);
  return repo.fetchMonth(userId: userId, month: month);
});

// ---------------------------------------------------------------------------
// All expenses (for History screen)
// ---------------------------------------------------------------------------

final allExpensesProvider =
    AsyncNotifierProvider.autoDispose<AllExpensesNotifier, List<Expense>>(() {
  return AllExpensesNotifier();
});

class AllExpensesNotifier extends AutoDisposeAsyncNotifier<List<Expense>> {
  @override
  Future<List<Expense>> build() async {
    final repo = ref.watch(expenseRepositoryProvider);
    final isDemo = ref.watch(demoModeActiveProvider);
    final userId = isDemo
        ? demoUserId
        : ref.watch(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return [];

    return repo.fetchAll(userId: userId);
  }

  void removeOptimistically(Expense expense) {
    if (state.value == null) return;
    state = AsyncData(
      state.value!.where((e) => e.id != expense.id).toList(),
    );
  }

  void addOptimistically(Expense expense) {
    if (state.value == null) return;
    final newList = List<Expense>.from(state.value!);
    int index = newList.indexWhere((e) => e.date.isBefore(expense.date));
    if (index == -1) index = newList.length;
    newList.insert(index, expense);
    state = AsyncData(newList);
  }
}
