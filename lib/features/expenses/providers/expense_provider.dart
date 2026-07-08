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
        .select()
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
        .select()
        .eq('user_id', userId)
        .order('expense_date', ascending: false);

    return (rows as List).map((r) => Expense.fromMap(r)).toList();
  }

  /// Insert a new expense. Returns the created row.
  Future<Expense> insert(Expense expense) async {
    final row = await _client
        .from('expenses')
        .insert(expense.toInsertMap())
        .select()
        .single();

    return Expense.fromMap(row);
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
        .select()
        .single();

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
    FutureProvider.autoDispose<List<Expense>>((ref) async {
  final repo = ref.watch(expenseRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  return repo.fetchAll(userId: userId);
});
