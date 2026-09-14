import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../../expenses/models/expense.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/providers/currency_provider.dart';

class WeeklyHeatmap extends ConsumerWidget {
  final List<Expense> expenses;

  const WeeklyHeatmap({super.key, required this.expenses});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    // Calculate total spend per day of week (1 = Monday, 7 = Sunday)
    final Map<int, double> spendByDay = {for (var i = 1; i <= 7; i++) i: 0.0};
    
    for (final exp in expenses) {
      spendByDay[exp.date.weekday] = (spendByDay[exp.date.weekday] ?? 0) + exp.amount;
    }

    final maxSpend = spendByDay.values.isEmpty ? 1.0 : spendByDay.values.reduce((a, b) => a > b ? a : b);
    final safeMax = maxSpend == 0.0 ? 1.0 : maxSpend;

    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Weekly Spending Heatmap', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
              ),
              const InfoTooltipButton(
                text: 'This shows which days of the week you tend to spend the most. Darker = more spending.',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(7, (index) {
              final weekday = index + 1;
              final spend = spendByDay[weekday] ?? 0.0;
              final intensity = (spend / safeMax).clamp(0.0, 1.0);
              
              // Color intensity calculation
              final baseColor = context.appColors.primary;
              final cellColor = spend == 0.0 
                ? context.appColors.outlineVariant.withValues(alpha: 0.2)
                : baseColor.withValues(alpha: 0.2 + (0.8 * intensity));

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
                  child: Tooltip(
                    message: 'Average spend on ${days[index]}: ${formatCurrency(spend, currencyCode)}',
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: cellColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          days[index],
                          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
