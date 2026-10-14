import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../../categories/providers/category_provider.dart';
import '../../models/insight_data.dart';

class MonthComparisonCard extends ConsumerWidget {
  final MonthComparison comparison;
  const MonthComparisonCard({super.key, required this.comparison});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUp = comparison.percentageChange >= 0;
    final pctColor = isUp ? context.appColors.error : context.appColors.secondary;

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('Month Comparison',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                  const InfoTooltipButton(
                    text:
                        'Compares how much you spent this month vs the same time last month. Red = spending more, Green = spending less.',
                  ),
                ],
              ),
              Row(
                children: [
                  Icon(
                    isUp ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    color: pctColor,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${comparison.percentageChange.abs().toStringAsFixed(1)}%',
                    style: AppTextStyles.dataMono(color: pctColor),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (comparison.categoryBreakdown.isEmpty)
            Text('No data to compare.',
                style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant))
          else
            ...comparison.categoryBreakdown.take(5).map((cb) {
              final cat = ref.watch(categoryProvider.notifier).byId(cb.categoryId);
              final change = cb.previousSpend > 0
                  ? ((cb.currentSpend - cb.previousSpend) / cb.previousSpend) * 100
                  : 0.0;
              final isCatUp = change >= 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(cat.name, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    Text(
                      '${isCatUp ? '+' : ''}${change.toStringAsFixed(1)}%',
                      style: AppTextStyles.dataMono(
                          color: isCatUp ? context.appColors.error : context.appColors.secondary),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
