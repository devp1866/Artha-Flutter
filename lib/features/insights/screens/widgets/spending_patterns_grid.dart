import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/providers/currency_provider.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../../categories/providers/category_provider.dart';
import '../../models/insight_data.dart';

class SpendingPatternsGrid extends ConsumerWidget {
  final SpendingPatterns patterns;
  const SpendingPatternsGrid({super.key, required this.patterns});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dowNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final dowName = patterns.highestSpendingDayOfWeek >= 1 && patterns.highestSpendingDayOfWeek <= 7
        ? dowNames[patterns.highestSpendingDayOfWeek]
        : 'N/A';

    final cat = patterns.mostFrequentCategoryId != null
        ? ref.watch(categoryProvider.notifier).byId(patterns.mostFrequentCategoryId!)
        : null;

    final currencyCode = ref.watch(currencyProvider);
    final fmt = NumberFormat.simpleCurrency(name: currencyCode);

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Spending Patterns',
                  style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
              const InfoTooltipButton(
                text: 'Key insights about your spending habits based on this month\'s transactions.',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: VisualPatternStat(
                  label: 'Highest Spend Day',
                  value: dowName,
                  icon: Icons.calendar_month_rounded,
                  iconColor: context.appColors.secondary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: cat != null
                    ? VisualPatternStat(
                        label: 'Most Frequent',
                        value: cat.name,
                        customIcon: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: cat.color.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(cat.icon, color: cat.color, size: 16),
                        ),
                      )
                    : const VisualPatternStat(
                        label: 'Most Frequent',
                        value: 'N/A',
                        icon: Icons.category_rounded,
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: VisualPatternStat(
                  label: 'Total Txs',
                  value: patterns.totalTransactionCount.toString(),
                  icon: Icons.receipt_long_rounded,
                  iconColor: context.appColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Avg per Tx',
                        style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text(
                      fmt.format(patterns.averageExpenseAmount),
                      style: AppTextStyles.headlineLgMobile(color: context.appColors.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class VisualPatternStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? iconColor;
  final Widget? customIcon;

  const VisualPatternStat({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.iconColor,
    this.customIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
        const SizedBox(height: 4),
        Row(
          children: [
            if (customIcon != null)
              Padding(padding: const EdgeInsets.only(right: 6.0), child: customIcon!)
            else if (icon != null)
              Padding(
                padding: const EdgeInsets.only(right: 6.0),
                child: Icon(icon, size: 18, color: iconColor ?? context.appColors.onSurfaceVariant),
              ),
            Expanded(
              child: Text(value,
                  style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ],
    );
  }
}
