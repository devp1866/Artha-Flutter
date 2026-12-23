import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/currency_provider.dart';
import '../../../../core/providers/privacy_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../models/insight_data.dart';

class ForecastCard extends ConsumerWidget {
  final Forecast forecast;
  final DateTime month;

  const ForecastCard({super.key, required this.forecast, required this.month});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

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
                  Text('Forecast',
                      style: AppTextStyles.titleMd(
                          color: context.appColors.onSurface)),
                  const InfoTooltipButton(
                    text:
                        "Based on your spending pace so far this month, this is our estimate of what you'll spend by month-end. It updates daily.",
                  ),
                ],
              ),
              if (forecast.onTrack)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.secondary.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline,
                          color: context.appColors.secondary, size: 14),
                      const SizedBox(width: 4),
                      Text('ON TRACK',
                          style: AppTextStyles.labelCaps(
                              color: context.appColors.secondary)),
                    ],
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.error.withValues(alpha: 0.1),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: context.appColors.error, size: 14),
                      const SizedBox(width: 4),
                      Text('OFF TRACK',
                          style: AppTextStyles.labelCaps(
                              color: context.appColors.error)),
                    ],
                  ),
                )
            ],
          ),
          const SizedBox(height: 2),
          Text('Projected total for this month based on daily average',
              style: AppTextStyles.bodySm(
                  color: context.appColors.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Projected Total',
                        style: AppTextStyles.labelCaps(
                            color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(
                      formatCurrency(
                        forecast.projectedMonthTotal,
                        currencyCode,
                        isMasked: isMasked,
                      ),
                      style: AppTextStyles.bodyLg(
                          color: context.appColors.onSurface),
                    ),
                    if (forecast.subscriptionCost.isPositive)
                      Text(
                        'incl. ${formatCurrency(forecast.subscriptionCost, currencyCode, isMasked: isMasked)} subscriptions',
                        style: AppTextStyles.bodySm(
                            color: context.appColors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Trailing 3M Avg Daily',
                        style: AppTextStyles.labelCaps(
                            color: context.appColors.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(
                      formatCurrency(
                        forecast.trailing3MonthAverageDailyRate,
                        currencyCode,
                        isMasked: isMasked,
                      ),
                      style: AppTextStyles.bodyLg(
                          color: context.appColors.onSurface),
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
