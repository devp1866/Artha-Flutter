import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/app_haptics.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../providers/budget_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final month = ref.watch(analyticsMonthProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(month);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final expensesAsync = ref.watch(analyticsMonthlyExpensesProvider);
    final expenses = expensesAsync.valueOrNull ?? <Expense>[];
    final currencyCode = ref.watch(currencyProvider);
    final subsTotal = (ref.watch(subscriptionsProvider).valueOrNull ?? [])
        .where((s) => s.isActive)
        .fold<double>(0, (sum, s) => sum + s.monthlyCost);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous month',
              onPressed: () {
                AppHaptics.lightImpact();
                ref.read(analyticsMonthProvider.notifier).state =
                    DateTime(month.year, month.month - 1);
              },
            ),
            Flexible(
              child: GestureDetector(
                onTap: () async {
                  AppHaptics.lightImpact();
                  final newDate = await showMonthYearPicker(context, month);
                  if (newDate != null) {
                    ref.read(analyticsMonthProvider.notifier).state = newDate;
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        monthLabel,
                        style: const TextStyle(fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 20),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next month',
              onPressed: () {
                AppHaptics.lightImpact();
                ref.read(analyticsMonthProvider.notifier).state =
                    DateTime(month.year, month.month + 1);
              },
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Budget',
            onPressed: () {
              AppHaptics.mediumImpact();
              context.push(AppRoutes.addBudget);
            },
          ),
        ],
      ),
      body: budgetsAsync.when(
        data: (budgets) {
          if (budgets.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No budgets set',
              subtitle: 'Create one to track your spending.',
              ctaLabel: 'Create Budget',
              onCta: () => context.push(AppRoutes.addBudget),
            );
          }

          // Compute overall safe-to-spend metric
          final overall =
              budgets.where((b) => b.categoryId == null).firstOrNull;
          final now = DateTime.now();
          final isCurrentMonth =
              now.year == month.year && now.month == month.month;
          final lastDayOfMonth = DateTime(month.year, month.month + 1, 0).day;
          final daysRemaining =
              isCurrentMonth ? (lastDayOfMonth - now.day).clamp(1, 31) : lastDayOfMonth;

          Widget? safeToSpendHeader;
          if (overall != null && overall.amount > 0) {
            final totalSpent = expenses.fold(0.0, (s, e) => s + e.amount);
            final remainingBudget =
                (overall.amount - totalSpent).clamp(0.0, double.infinity);
            final safePerDay = remainingBudget / daysRemaining;

            safeToSpendHeader = Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: AppRadius.lgAll,
                border: Border.all(
                  color: safePerDay > 0
                      ? colors.secondaryContainer.withValues(alpha: 0.3)
                      : colors.error.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (safePerDay > 0
                              ? colors.secondaryContainer
                              : colors.error)
                          .withValues(alpha: 0.12),
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Icon(
                      Icons.shield_outlined,
                      color: safePerDay > 0
                          ? colors.secondaryContainer
                          : colors.error,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DAILY SAFE-TO-SPEND',
                          style: AppTextStyles.labelCaps(
                              color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatCurrency(safePerDay, currencyCode)} / day',
                          style: AppTextStyles.titleMd(
                            color: safePerDay > 0
                                ? colors.secondaryContainer
                                : colors.error,
                          ).copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$daysRemaining days remaining in month',
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          final itemCount =
              budgets.length + (subsTotal > 0 ? 1 : 0) + (safeToSpendHeader != null ? 1 : 0);

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: itemCount,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, i) {
              // 0. Safe to spend header if present
              if (safeToSpendHeader != null && i == 0) {
                return safeToSpendHeader;
              }

              final budgetIndex = safeToSpendHeader != null ? i - 1 : i;

              // Subscriptions card at the end
              if (budgetIndex == budgets.length) {
                final pct = overall != null && overall.amount > 0
                    ? subsTotal / overall.amount
                    : null;
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: AppRadius.lgAll,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: Icon(Icons.subscriptions_rounded,
                            color: colors.primary),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Subscriptions',
                                style: AppTextStyles.titleMd(
                                    color: colors.onSurface)),
                            const SizedBox(height: 2),
                            Text(
                              pct != null
                                  ? '${(pct * 100).toStringAsFixed(0)}% of your overall budget'
                                  : 'Monthly recurring cost',
                              style: AppTextStyles.bodySm(
                                  color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(formatCurrency(subsTotal, currencyCode),
                          style: AppTextStyles.titleMd(
                              color: colors.primary)),
                    ],
                  ),
                );
              }

              final budget = budgets[budgetIndex];
              final cat = budget.categoryId != null
                  ? ref
                      .watch(categoryProvider.notifier)
                      .byId(budget.categoryId!)
                  : null;
              final catName = cat?.name ?? 'Overall (All Categories)';
              final catIcon = cat?.icon ?? Icons.all_inclusive;
              final catColor = cat?.color ?? colors.primary;

              // Compute actual spending for this budget
              final spent = expenses
                  .where((e) =>
                      budget.categoryId == null ||
                      e.categoryId == budget.categoryId)
                  .fold(0.0, (sum, e) => sum + e.amount);
              final progress =
                  budget.amount > 0 ? (spent / budget.amount).clamp(0.0, 1.0) : 0.0;
              final percent =
                  budget.amount > 0 ? (spent / budget.amount * 100).round() : 0;
              final remaining = budget.amount - spent;

              // Color stages: Teal (<70%), Amber (70-90%), Coral (>90%)
              final progressColor = percent > 90
                  ? colors.error
                  : percent >= 70
                      ? Colors.amber
                      : colors.secondaryContainer;

              return Dismissible(
                key: ValueKey(budget.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: colors.error,
                    borderRadius: AppRadius.lgAll,
                  ),
                  child: Icon(Icons.delete_outline, color: colors.onError),
                ),
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Budget'),
                      content: const Text(
                          'Are you sure you want to delete this budget?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('Delete',
                              style: TextStyle(color: colors.error)),
                        ),
                      ],
                    ),
                  );
                },
                onDismissed: (_) async {
                  try {
                    await ref
                        .read(budgetRepositoryProvider)
                        .deleteBudget(budget.id);
                    ref.invalidate(monthlyBudgetsProvider);
                    ref.invalidate(homeBudgetsProvider);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Budget deleted')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                },
                child: InkWell(
                  onTap: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.editBudget, extra: budget);
                  },
                  borderRadius: AppRadius.lgAll,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: AppRadius.lgAll,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.12),
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(catIcon, color: catColor, size: 20),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(catName,
                                            style: AppTextStyles.titleMd(
                                                color: colors.onSurface)),
                                      ),
                                      if (budget.categoryId == null &&
                                          subsTotal > 0) ...[
                                        const SizedBox(width: 6),
                                        Text('📱 Auto',
                                            style: AppTextStyles.bodySm(
                                                color: colors.onSurfaceVariant)),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Spent ${formatCurrency(spent, currencyCode)} of ${formatCurrency(budget.amount, currencyCode)} ($percent%)',
                                    style: AppTextStyles.bodySm(
                                        color: colors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatCurrency(budget.amount, currencyCode),
                                  style: AppTextStyles.titleMd(
                                          color: colors.onSurface)
                                      .copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  remaining >= 0
                                      ? '${formatCurrency(remaining, currencyCode)} left'
                                      : '${formatCurrency(remaining.abs(), currencyCode)} over',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: progressColor,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),

                        // Multi-stage progress bar
                        ClipRRect(
                          borderRadius: AppRadius.pill,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: colors.surfaceContainerHighest,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(progressColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load budgets.',
          onRetry: () {
            ref.invalidate(monthlyBudgetsProvider);
            ref.invalidate(analyticsMonthlyExpensesProvider);
          },
        ),
      ),
    );
  }
}
