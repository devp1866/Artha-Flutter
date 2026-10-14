import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/expense.dart';

/// Thrown when the device has no internet connection.
class OfflineException implements Exception {
  const OfflineException();
  @override
  String toString() => 'No internet connection. Please check your network and try again.';
}

// =============================================================================
// Repository
// =============================================================================

class ExpenseRepository {
  final SupabaseClient _client;

  ExpenseRepository(this._client);

  /// Fetch all expenses for [userId] in the given [month].
  Future<List<Expense>> fetchMonth({
    required String userId,
    required DateTime month,
  }) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);

    final rows = await _client
        .from('expenses')
        .select('*, tags(*)')
        .eq('user_id', userId)
        .gte('expense_date', _fmt(start))
        .lt('expense_date', _fmt(end))
        .order('expense_date', ascending: false);

    return (rows as List).map((r) => Expense.fromMap(r)).toList();
  }

  /// Fetch all expenses for [userId], grouped-by-month summary.
  /// Returns a map of `yyyy-MM` → total amount.
  Future<List<Expense>> fetchAll({required String userId}) async {
    final rows = await _client
        .from('expenses')
        .select('*, tags(*)')
        .eq('user_id', userId)
        .order('expense_date', ascending: false);

    return (rows as List).map((r) => Expense.fromMap(r)).toList();
  }

  /// Fetch expenses for [userId] within a date range (inclusive).
  /// Use instead of [fetchAll] when you only need a limited time window.
  Future<List<Expense>> fetchForRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await _client
        .from('expenses')
        .select('*, tags(*)')
        .eq('user_id', userId)
        .gte('expense_date', _fmt(from))
        .lte('expense_date', _fmt(to))
        .order('expense_date', ascending: false);

    return (rows as List).map((r) => Expense.fromMap(r)).toList();
  }

  /// Fetch a single page of expenses with optional server-side filters.
  /// [page] is 0-indexed. Returns empty list when no more data.
  Future<List<Expense>> fetchPage({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    List<String>? tagIds,
    String? searchText, // searches note via ilike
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
      // inclusive: add 1 day and use lt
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
      transformQuery = query.order('expense_date', ascending: true);
    } else if (sortType == 2) {
      transformQuery = query.order('amount', ascending: false);
    } else if (sortType == 3) {
      transformQuery = query.order('amount', ascending: true);
    } else {
      transformQuery = query.order('expense_date', ascending: false);
    }

    final rows = await transformQuery.range(from, to);

    var expenses = (rows as List).map((r) => Expense.fromMap(r)).toList();

    // Tag filter is post-fetch because tags are a nested join
    if (tagIds != null && tagIds.isNotEmpty) {
      expenses = expenses
          .where((e) => e.tags.any((t) => tagIds.contains(t.id)))
          .toList();
    }

    return expenses;
  }

  /// Insert a new expense. Returns the created row.
  Future<Expense> insert(Expense expense) async {
    try {
      final row = await _client
          .from('expenses')
          .insert(expense.toInsertMap())
          .select('*, tags(*)')
          .single();

      final createdExpense = Expense.fromMap(row);

      if (expense.tags.isNotEmpty) {
        final tagInserts = expense.tags.map((t) => {
          'expense_id': createdExpense.id,
          'tag_id': t.id,
        }).toList();
        await _client.from('expense_tags').insert(tagInserts);
        return createdExpense.copyWith(tags: expense.tags);
      }

      return createdExpense;
    } on SocketException {
      throw const OfflineException();
    }
  }

  /// Bulk insert a list of expenses efficiently in batches
  Future<void> bulkInsert(List<Expense> expenses) async {
    // Supabase standard bulk insert limit is generally around 1000-2000 per request, but 500 is very safe for mobile payloads
    const batchSize = 500;
    
    for (var i = 0; i < expenses.length; i += batchSize) {
      final end = (i + batchSize < expenses.length) ? i + batchSize : expenses.length;
      final batch = expenses.sublist(i, end);
      
      final insertData = batch.map((e) => e.toInsertMap()).toList();
      await _client.from('expenses').insert(insertData);
    }
  }

  /// Helper to clean up orphaned tags
  Future<void> _cleanupOrphanedTags(List<String> tagIds) async {
    for (final tagId in tagIds) {
      final res = await _client
          .from('expense_tags')
          .select('expense_id')
          .eq('tag_id', tagId)
          .limit(1);
      if (res.isEmpty) {
        await _client.from('tags').delete().eq('id', tagId);
      }
    }
  }

  /// Update an existing expense.
  Future<Expense> update(Expense expense) async {
    // 1. Fetch old tags to see what might be removed
    final oldRow = await _client.from('expenses').select('tags(id)').eq('id', expense.id).maybeSingle();
    final oldTagIds = (oldRow?['tags'] as List?)?.map((t) => t['id'] as String).toList() ?? [];

    final row = await _client
        .from('expenses')
        .update({
          'category_id': expense.categoryId,
          'amount': expense.amount,
          'expense_date': _fmt(expense.date),
          'note': expense.note,
        })
        .eq('id', expense.id)
        .select('*, tags(*)')
        .single();

    // Re-sync tags
    await _client.from('expense_tags').delete().eq('expense_id', expense.id);
    if (expense.tags.isNotEmpty) {
      final tagInserts = expense.tags.map((t) => {
        'expense_id': expense.id,
        'tag_id': t.id,
      }).toList();
      await _client.from('expense_tags').insert(tagInserts);
    }
    
    // Check for orphaned tags
    final newTagIds = expense.tags.map((t) => t.id).toSet();
    final removedTagIds = oldTagIds.where((id) => !newTagIds.contains(id)).toList();
    if (removedTagIds.isNotEmpty) {
      await _cleanupOrphanedTags(removedTagIds);
    }

    return Expense.fromMap(row).copyWith(tags: expense.tags);
  }

  /// Delete an expense by id.
  Future<void> delete(String id) async {
    try {
      final oldRow = await _client.from('expenses').select('tags(id)').eq('id', id).maybeSingle();
      final oldTagIds = (oldRow?['tags'] as List?)?.map((t) => t['id'] as String).toList() ?? [];

      await _client.from('expenses').delete().eq('id', id);

      if (oldTagIds.isNotEmpty) {
        await _cleanupOrphanedTags(oldTagIds);
      }
    } on SocketException {
      throw const OfflineException();
    }
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

// =============================================================================
// Providers
// =============================================================================

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return ExpenseRepository(client);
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
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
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
    final client = ref.watch(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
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
    // Find index to maintain sorting by date desc
    int index = newList.indexWhere((e) => e.date.isBefore(expense.date));
    if (index == -1) index = newList.length;
    newList.insert(index, expense);
    state = AsyncData(newList);
  }
}
