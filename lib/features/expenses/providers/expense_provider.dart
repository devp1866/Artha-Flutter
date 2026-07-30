import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/expense.dart';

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

  /// Insert a new expense. Returns the created row.
  Future<Expense> insert(Expense expense) async {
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
      
      // Return with tags since they were just inserted
      return createdExpense.copyWith(tags: expense.tags);
    }

    return createdExpense;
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

  /// Update an existing expense.
  Future<Expense> update(Expense expense) async {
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
      
      return Expense.fromMap(row).copyWith(tags: expense.tags);
    }

    return Expense.fromMap(row);
  }

  /// Delete an expense by id.
  Future<void> delete(String id) async {
    await _client.from('expenses').delete().eq('id', id);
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
