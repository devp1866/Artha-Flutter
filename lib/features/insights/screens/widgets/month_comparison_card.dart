import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/currency_provider.dart';
import '../../../../core/providers/privacy_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../../categories/providers/category_provider.dart';
import '../../models/insight_data.dart';

class MonthComparisonCard extends ConsumerWidget {
  final MonthComparison comparison;
  const MonthComparisonCard({super.key, required this.comparison});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);
    final hasPrev = comparison.previousTotal.isPositive;
    final isUp = comparison.percentageChange >= 0;
    final pctColor =
        isUp ? context.appColors.error : context.appColors.secondary;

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
                      style: AppTextStyles.titleMd(
                          color: context.appColors.onSurface)),
                  const InfoTooltipButton(
                    text:
                        'Compares how much you spent this month vs last month. Red = spending more, Green = spending less.',
                  ),
                ],
              ),
              if (!hasPrev && comparison.currentTotal.isPositive)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.appColors.primary.withValues(alpha: 0.14),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Text(
                    'NEW',
                    style: AppTextStyles.labelCaps(
                      color: context.appColors.primary,
                    ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                )
              else
                Row(
                  children: [
                    Icon(
                      isUp
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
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
                style: AppTextStyles.bodySm(
                    color: context.appColors.onSurfaceVariant))
          else
            ...comparison.categoryBreakdown.take(5).map((cb) {
              final cat =
                  ref.watch(categoryProvider.notifier).byId(cb.categoryId);
              final delta = cb.currentSpend - cb.previousSpend;
              final isNew = !cb.previousSpend.isPositive && cb.currentSpend.isPositive;
              final change = cb.previousSpend.isPositive
                  ? delta.ratioTo(cb.previousSpend) * 100
                  : 0.0;
              final isCatUp = delta.isPositive;
              final deltaColor = isNew
                  ? context.appColors.primary
                  : (isCatUp
                      ? context.appColors.error
                      : context.appColors.secondary);
              final absDeltaStr = formatCurrency(
                delta.abs(),
                currencyCode,
                isMasked: isMasked,
              );

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5.0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        cat.name,
                        style: AppTextStyles.bodyLg(
                            color: context.appColors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${!delta.isNegative ? '+' : '-'}$absDeltaStr',
                      style: AppTextStyles.dataMono(color: deltaColor)
                          .copyWith(fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                    if (isNew)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: context.appColors.primary
                              .withValues(alpha: 0.14),
                          borderRadius: AppRadius.pill,
                        ),
                        child: Text(
                          'NEW',
                          style: AppTextStyles.labelCaps(
                            color: context.appColors.primary,
                          ).copyWith(
                              fontSize: 9.5, fontWeight: FontWeight.w700),
                        ),
                      )
                    else
                      Text(
                        '${isCatUp ? '+' : ''}${change.toStringAsFixed(0)}%',
                        style: AppTextStyles.dataMono(color: deltaColor),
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
