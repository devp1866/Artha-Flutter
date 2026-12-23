import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../providers/income_provider.dart';

/// Displays monthly income, spent, net balance, savings rate, and
/// "Safe to spend today" (prompting for a budget or income if neither exists).
class CashFlowSummaryCard extends ConsumerWidget {
  const CashFlowSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final summary = ref.watch(monthlyCashFlowProvider);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    final savingsText = summary.savingsRatePercent == null
        ? '—'
        : '${summary.savingsRatePercent!.toStringAsFixed(0)}%';

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: BorderSide(color: colors.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'MONTHLY CASH FLOW',
                  style: AppTextStyles.labelCaps(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                TextButton(
                  onPressed: () => context.push(AppRoutes.incomes),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Manage Income'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: _MetricColumn(
                    label: 'Income',
                    value: formatCurrency(
                      summary.income,
                      currencyCode,
                      isMasked: isMasked,
                    ),
                    color: colors.secondary,
                  ),
                ),
                Expanded(
                  child: _MetricColumn(
                    label: 'Spent',
                    value: formatCurrency(
                      summary.spent,
                      currencyCode,
                      isMasked: isMasked,
                    ),
                    color: colors.onSurface,
                  ),
                ),
                Expanded(
                  child: _MetricColumn(
                    label: 'Balance',
                    value: formatCurrency(
                      summary.balance,
                      currencyCode,
                      isMasked: isMasked,
                    ),
                    color: summary.balance.isNegative
                        ? colors.error
                        : colors.secondary,
                  ),
                ),
                Expanded(
                  child: _MetricColumn(
                    label: 'Saved',
                    value: savingsText,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            const Divider(height: AppSpacing.lg),
            if (!summary.hasBudgetOrIncome)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Set a monthly budget or add income to unlock Safe to Spend today.',
                      style: AppTextStyles.bodySm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push(AppRoutes.budgets),
                    child: const Text('Set Limit'),
                  ),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Safe to spend today',
                          style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (summary.unpaidBillsDue.isPositive)
                          Text(
                            'Reserves ${formatCurrency(summary.unpaidBillsDue, currencyCode, isMasked: isMasked)} for unpaid bills',
                            style: AppTextStyles.bodyXs(
                              color: colors.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    formatCurrency(
                      summary.safeToSpendToday!,
                      currencyCode,
                      isMasked: isMasked,
                    ),
                    style: AppTextStyles.titleMd(
                      color: summary.safeToSpendToday!.isPositive
                          ? colors.secondary
                          : colors.error,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.bodyXs(
            color: context.appColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTextStyles.dataMono(color: color).copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}
