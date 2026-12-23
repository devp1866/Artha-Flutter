import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/budget.dart';

// =============================================================================
// Repository
// =============================================================================

class BudgetRepository implements IBudgetRepository {
  final SupabaseClient _client;
  BudgetRepository(this._client);

  @override
  Future<List<Budget>> fetchForMonth({
    required String userId,
    required int year,
    required int month,
  }) async {
    return fetchAllPaged<Budget>(
      idOf: (b) => b.id,
      fetchPage: (from, to) async {
        final rows = await _client
            .from('budgets')
            .select()
            .eq('user_id', userId)
            .eq('year', year)
            .eq('month', month)
            .order('id', ascending: true)
            .range(from, to);
        return (rows as List)
            .map((r) => Budget.fromMap(Map<String, dynamic>.from(r as Map)))
            .toList();
      },
    );
  }

  @override
  Future<List<Budget>> fetchAll(String userId) async {
    try {
      return await fetchAllPaged<Budget>(
        idOf: (b) => b.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('budgets')
              .select()
              .eq('user_id', userId)
              .order('year', ascending: false)
              .order('month', ascending: false)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 8));
          return (rows as List)
              .map((r) => Budget.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> insertBudget(Budget b) async {
    await _client.from('budgets').insert(b.toInsertMap());
  }

  @override
  Future<void> updateBudget(Budget b) async {
    await _client
        .from('budgets')
        .update({'amount': b.amount.toDecimalString()})
        .eq('id', b.id);
  }

  @override
  Future<void> deleteBudget(String id) async {
    await _client.from('budgets').delete().eq('id', id);
  }

  /// Copies non-overlapping budgets from [fromYear]/[fromMonth] into
  /// [toYear]/[toMonth] and returns how many budgets were inserted.
  @override
  Future<int> copyBudgetsFromMonth({
    required String userId,
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  }) async {
    final source = await fetchForMonth(
      userId: userId,
      year: fromYear,
      month: fromMonth,
    );
    if (source.isEmpty) return 0;

    final existing = await fetchForMonth(
      userId: userId,
      year: toYear,
      month: toMonth,
    );
    final existingKeys =
        existing.map((b) => b.categoryId ?? '_overall_').toSet();

    int inserted = 0;
    for (final b in source) {
      final key = b.categoryId ?? '_overall_';
      if (existingKeys.contains(key)) continue;
      await insertBudget(
        Budget(
          id: '',
          userId: userId,
          year: toYear,
          month: toMonth,
          categoryId: b.categoryId,
          amount: b.amount,
        ),
      );
      existingKeys.add(key);
      inserted++;
    }
    return inserted;
  }
}

// =============================================================================
// Providers
// =============================================================================

final budgetRepositoryProvider = Provider<IBudgetRepository>((ref) {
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
  ref.watch(expenseDataVersionProvider);
  final repo = ref.watch(expenseRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final month = ref.watch(analyticsMonthProvider);
  return repo.fetchMonth(userId: userId, month: month);
});

// =============================================================================
// Budget Continuity (Auto-Renew Preference) & Burn-Rate Pace Projection
// =============================================================================

const _autoRenewBudgetsPrefKey = 'budgets_auto_renew_enabled';

class AutoRenewBudgetsNotifier extends StateNotifier<bool> {
  AutoRenewBudgetsNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_autoRenewBudgetsPrefKey);
    if (saved != null && mounted) {
      state = saved;
    }
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoRenewBudgetsPrefKey, value);
  }
}

final autoRenewBudgetsProvider =
    StateNotifierProvider<AutoRenewBudgetsNotifier, bool>((ref) {
  return AutoRenewBudgetsNotifier();
});

class BudgetPaceProjection {
  final Money spent;
  final Money budget;
  final Money dailyRate;
  final Money projectedEndSpend;
  final Money safeDailyAllowance;
  final int daysElapsed;
  final int daysRemaining;
  final bool isOverBudget;
  final bool willExceed;
  final double? estimatedDaysUntilExhausted;

  const BudgetPaceProjection({
    required this.spent,
    required this.budget,
    required this.dailyRate,
    required this.projectedEndSpend,
    required this.safeDailyAllowance,
    required this.daysElapsed,
    required this.daysRemaining,
    required this.isOverBudget,
    required this.willExceed,
    this.estimatedDaysUntilExhausted,
  });
}

/// Computes current-month pace & exhaustion projection for a budget.
/// Returns `null` when [budget] <= 0 or [month] is not the active calendar month.
BudgetPaceProjection? computeBudgetPaceProjection({
  required Money spent,
  required Money budget,
  required DateTime month,
  DateTime? now,
}) {
  if (!budget.isPositive) return null;
  final clock = now ?? DateTime.now();
  if (month.year != clock.year || month.month != clock.month) {
    return null;
  }

  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final daysElapsed = clock.day.clamp(1, daysInMonth);
  final daysRemaining = (daysInMonth - daysElapsed).clamp(0, 31);
  final dailyRate = spent.divideByInt(daysElapsed);
  final projectedEndSpend = spent.multiplyByFraction(daysInMonth, daysElapsed);
  final remaining = budget - spent;
  final isOverBudget = spent > budget;
  final willExceed = !isOverBudget && projectedEndSpend > budget;

  double? daysUntilExhausted;
  if (isOverBudget) {
    daysUntilExhausted = 0;
  } else if (dailyRate.isPositive && remaining.isPositive) {
    daysUntilExhausted = remaining.ratioTo(dailyRate);
  }

  final safeDaily = (remaining.isPositive && daysRemaining > 0)
      ? remaining.divideByInt(daysRemaining)
      : Money.zero;

  return BudgetPaceProjection(
    spent: spent,
    budget: budget,
    dailyRate: dailyRate,
    projectedEndSpend: projectedEndSpend,
    safeDailyAllowance: safeDaily,
    daysElapsed: daysElapsed,
    daysRemaining: daysRemaining,
    isOverBudget: isOverBudget,
    willExceed: willExceed,
    estimatedDaysUntilExhausted: daysUntilExhausted,
  );
}
