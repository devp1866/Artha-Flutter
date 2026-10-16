import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/budget.dart';

// =============================================================================
// Repository
// =============================================================================

class BudgetRepository {
  final SupabaseClient _client;
  BudgetRepository(this._client);

  Future<List<Budget>> fetchForMonth({
    required String userId,
    required int year,
    required int month,
  }) async {
    final rows = await _client
        .from('budgets')
        .select()
        .eq('user_id', userId)
        .eq('year', year)
        .eq('month', month);

    return (rows as List).map((r) => Budget.fromMap(r)).toList();
  }

  Future<List<Budget>> fetchAll(String userId) async {
    try {
      final rows = await _client
          .from('budgets')
          .select()
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 8));
      return (rows as List).map((r) => Budget.fromMap(r)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> insertBudget(Budget b) async {
    await _client.from('budgets').insert(b.toInsertMap());
  }

  Future<void> updateBudget(Budget b) async {
    await _client
        .from('budgets')
        .update({'amount': b.amount})
        .eq('id', b.id);
  }

  Future<void> deleteBudget(String id) async {
    await _client.from('budgets').delete().eq('id', id);
  }
}

// =============================================================================
// Providers
// =============================================================================

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepository(ref.watch(supabaseClientProvider));
});

/// Budgets for the currently selected analytics month.
final analyticsMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

enum AnalyticsPeriod { month1, month3, month6, year1 }

final analyticsPeriodProvider = StateProvider<AnalyticsPeriod>((ref) {
  return AnalyticsPeriod.month1;
});

final monthlyBudgetsProvider =
    FutureProvider.autoDispose<List<Budget>>((ref) async {
  final repo = ref.watch(budgetRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final month = ref.watch(analyticsMonthProvider);
  return repo.fetchForMonth(
    userId: userId,
    year: month.year,
    month: month.month,
  );
});

final homeBudgetsProvider = FutureProvider.autoDispose<List<Budget>>((ref) async {
  final repo = ref.watch(budgetRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final month = ref.watch(currentMonthProvider);
  return repo.fetchForMonth(
    userId: userId,
    year: month.year,
    month: month.month,
  );
});

final analyticsMonthlyExpensesProvider =
    FutureProvider.autoDispose<List<Expense>>((ref) async {
  final repo = ref.watch(expenseRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final month = ref.watch(analyticsMonthProvider);
  return repo.fetchMonth(userId: userId, month: month);
});
