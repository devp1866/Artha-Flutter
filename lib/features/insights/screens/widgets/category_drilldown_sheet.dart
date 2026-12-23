import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/providers/currency_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/empty_state_widget.dart';
import '../../../analytics/providers/budget_provider.dart';
import '../../../categories/providers/category_provider.dart';
import '../../../expenses/models/expense.dart';
import '../../../history/screens/widgets/transaction_action_sheet.dart';

/// Draggable interactive bottom sheet that provides an exhaustive drill-down
/// into a category's monthly spending, KPI velocity metrics, and transaction history.
class CategoryDrilldownSheet extends ConsumerWidget {
  final String categoryId;
  final List<Expense> allMonthExpenses;
  final DateTime selectedMonth;

  const CategoryDrilldownSheet({
    super.key,
    required this.categoryId,
    required this.allMonthExpenses,
    required this.selectedMonth,
  });

  static Future<void> show({
    required BuildContext context,
    required String categoryId,
    required List<Expense> allMonthExpenses,
    required DateTime selectedMonth,
  }) {
    AppHaptics.selectionClick();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => CategoryDrilldownSheet(
        categoryId: categoryId,
        allMonthExpenses: allMonthExpenses,
        selectedMonth: selectedMonth,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currency = ref.watch(currencyProvider);
    final category = ref.watch(categoryProvider.notifier).byId(categoryId);

    // Filter expenses belonging to this category
    final categoryExpenses = allMonthExpenses
        .where((e) => e.categoryId == categoryId)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final totalCategorySpend =
        Money.sum(categoryExpenses.map((e) => e.amount));
    final totalMonthSpend =
        Money.sum(allMonthExpenses.map((e) => e.amount));
    final spendPercentage = totalMonthSpend.isPositive
        ? totalCategorySpend.ratioTo(totalMonthSpend) * 100
        : 0.0;

    // Check category budget
    final budgets = ref.watch(monthlyBudgetsProvider).valueOrNull ?? [];
    final categoryBudget = budgets
        .where((b) => b.categoryId == categoryId)
        .firstOrNull;
    final hasBudget = categoryBudget != null && categoryBudget.amount.isPositive;
    final budgetAmount = categoryBudget?.amount ?? Money.zero;
    final isOverBudget = hasBudget && totalCategorySpend > budgetAmount;
    final budgetProgress = hasBudget
        ? totalCategorySpend.ratioTo(budgetAmount).clamp(0.0, 1.0)
        : 0.0;

    // KPI computations
    final txCount = categoryExpenses.length;
    final avgPerTx = txCount > 0 ? totalCategorySpend.divideByInt(txCount) : Money.zero;
    final peakExpense = categoryExpenses.isNotEmpty
        ? categoryExpenses.reduce((a, b) => a.amount > b.amount ? a : b)
        : null;

    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: AppRadius.pill,
                ),
              ),
            ),

            // Header Hero Banner
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.mdValue),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: category.color.withValues(alpha: 0.18),
                        ),
                        child: Icon(category.icon, color: category.color, size: 24),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category.name,
                              style: AppTextStyles.titleLg(color: colors.onSurface),
                            ),
                            Text(
                              '$monthLabel • ${spendPercentage.toStringAsFixed(1)}% of total spend',
                              style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Spent',
                        style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            formatCurrency(totalCategorySpend, currency),
                            style: AppTextStyles.dataMonoHero(color: colors.primaryContainer),
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Budget progress bar if set
                  if (hasBudget) ...[
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: AppRadius.pill,
                      child: LinearProgressIndicator(
                        value: budgetProgress,
                        minHeight: 6,
                        color: isOverBudget ? colors.error : colors.primaryContainer,
                        backgroundColor: colors.surfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isOverBudget
                                ? 'Over budget by ${formatCurrency(totalCategorySpend - budgetAmount, currency)}'
                                : '${formatCurrency(budgetAmount - totalCategorySpend, currency)} remaining',
                            style: AppTextStyles.bodyXs(
                              color: isOverBudget ? colors.error : colors.primaryContainer,
                            ).copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            'Budget: ${formatCurrency(budgetAmount, currency)}',
                            style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                    Builder(
                      builder: (_) {
                        final pace = computeBudgetPaceProjection(
                          spent: totalCategorySpend,
                          budget: budgetAmount,
                          month: selectedMonth,
                        );
                        if (pace == null || !pace.dailyRate.isPositive) {
                          return const SizedBox.shrink();
                        }
                        final Color paceColor;
                        final String paceText;
                        if (pace.isOverBudget) {
                          paceColor = colors.error;
                          paceText =
                              'Current pace: ${formatCurrency(pace.dailyRate, currency)}/day (limit exceeded)';
                        } else if (pace.willExceed &&
                            pace.estimatedDaysUntilExhausted != null) {
                          paceColor = Colors.amber;
                          final daysLeft = pace.estimatedDaysUntilExhausted!.ceil();
                          paceText =
                              'At ${formatCurrency(pace.dailyRate, currency)}/day pace, budget runs out in ~$daysLeft day${daysLeft == 1 ? '' : 's'}';
                        } else {
                          paceColor = colors.secondaryContainer;
                          paceText =
                              'On track • Safe pace ${formatCurrency(pace.safeDailyAllowance, currency)}/day (${pace.daysRemaining}d left)';
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Icon(Icons.speed_rounded, size: 14, color: paceColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  paceText,
                                  style: AppTextStyles.bodyXs(color: paceColor),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // KPI Metrics Row
            Row(
              children: [
                Expanded(
                  child: _KpiBox(
                    label: 'TRANSACTIONS',
                    value: '$txCount',
                    icon: Icons.receipt_long_outlined,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _KpiBox(
                    label: 'AVERAGE',
                    value: formatCurrency(avgPerTx, currency),
                    icon: Icons.functions_rounded,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _KpiBox(
                    label: 'PEAK SPEND',
                    value: peakExpense != null
                        ? formatCurrency(peakExpense.amount, currency)
                        : '-',
                    icon: Icons.trending_up_rounded,
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.lg),

            // Transaction History Section Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'EXPENSES THIS MONTH',
                  style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
                ),
                Text(
                  '$txCount ${txCount == 1 ? 'item' : 'items'}',
                  style: AppTextStyles.bodyXs(color: colors.outline),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.sm),

            if (categoryExpenses.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: EmptyStateWidget(
                  icon: category.icon,
                  title: 'No expenses recorded',
                  subtitle: 'No transactions in ${category.name} for $monthLabel.',
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: categoryExpenses.length,
                separatorBuilder: (_, __) => Divider(
                  color: colors.cardBorder,
                  height: 1,
                ),
                itemBuilder: (context, i) {
                  final expense = categoryExpenses[i];
                  final formattedDate = DateFormat('EEE, d MMM').format(expense.date);

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.smValue),
                      onTap: () {
                        AppHaptics.lightImpact();
                        context.push(AppRoutes.addExpense, extra: expense);
                      },
                      onLongPress: () {
                        TransactionActionSheet.show(context, expense);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    expense.note?.isNotEmpty == true
                                        ? expense.note!
                                        : category.name,
                                    style: AppTextStyles.bodyMd(color: colors.onSurface)
                                        .copyWith(fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formattedDate,
                                    style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 120),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  formatCurrency(expense.amount, currency),
                                  style: AppTextStyles.dataMonoHeadline(color: colors.onSurface),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

            const SizedBox(height: AppSpacing.xl),
          ],
        );
      },
    );
  }
}

class _KpiBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _KpiBox({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.smValue),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: colors.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)
                      .copyWith(fontSize: 8.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: AppTextStyles.bodyMd(color: colors.onSurface).copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
