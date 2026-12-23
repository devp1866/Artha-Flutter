import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../demo/demo_mode_service.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../settings/providers/recurring_expense_provider.dart';
import '../models/income.dart';
import '../repositories/income_repository.dart';
import '../services/cash_flow_calculator.dart';

final incomeDataVersionProvider = StateProvider<int>((ref) => 0);

final allIncomesProvider = FutureProvider.autoDispose<List<Income>>((ref) async {
  ref.watch(incomeDataVersionProvider);
  final isDemo = ref.watch(demoModeActiveProvider);
  final userId = isDemo
      ? demoUserId
      : ref.watch(currentSessionProvider)?.user.id;
  if (userId == null) return const [];
  return ref.watch(incomeRepositoryProvider).fetchAll(userId: userId);
});

final monthlyIncomesProvider =
    FutureProvider.autoDispose<List<Income>>((ref) async {
  ref.watch(incomeDataVersionProvider);
  final isDemo = ref.watch(demoModeActiveProvider);
  final userId = isDemo
      ? demoUserId
      : ref.watch(currentSessionProvider)?.user.id;
  if (userId == null) return const [];
  final month = ref.watch(currentMonthProvider);
  return ref
      .watch(incomeRepositoryProvider)
      .fetchMonth(userId: userId, month: month);
});

/// Finds the most recent income entry mentioning "salary" (case-insensitive),
/// falling back to the latest income entry if none mentions "salary".
final lastSalaryIncomeProvider = Provider.autoDispose<Income?>((ref) {
  final all = ref.watch(allIncomesProvider).valueOrNull ?? const [];
  if (all.isEmpty) return null;
  final sorted = [...all]..sort((a, b) => b.date.compareTo(a.date));
  return sorted
          .where((i) => i.source.toLowerCase().contains('salary'))
          .firstOrNull ??
      sorted.first;
});

final monthlyCashFlowProvider =
    Provider.autoDispose<MonthlyCashFlowSummary>((ref) {
  final month = ref.watch(currentMonthProvider);
  final expenses = ref.watch(monthlyExpensesProvider).valueOrNull ?? const [];
  final incomes = ref.watch(monthlyIncomesProvider).valueOrNull ?? const [];
  final budgets = ref.watch(homeBudgetsProvider).valueOrNull ?? const [];
  final recurring =
      ref.watch(recurringExpensesProvider).valueOrNull ?? const [];

  final monthIncome = Money.sum(incomes.map((i) => i.amount));
  final overallBudget = Money.sum(
    budgets.where((b) => b.categoryId == null).map((b) => b.amount),
  );

  return computeMonthlyCashFlow(
    monthIncome: monthIncome,
    overallBudget: overallBudget,
    monthExpenses: expenses,
    recurringBills: recurring,
    month: month,
    today: DateTime.now(),
  );
});
