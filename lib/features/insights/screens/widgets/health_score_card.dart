import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../models/insight_data.dart';

class HealthScoreCard extends StatelessWidget {
  final InsightData insight;
  const HealthScoreCard({super.key, required this.insight});

  @override
  Widget build(BuildContext context) {
    final hb = insight.healthBreakdown;

    Color getGradeColor(String grade) {
      switch (grade) {
        case 'A':
          return const Color(0xFF4CAF50);
        case 'B':
          return const Color(0xFF8BC34A);
        case 'C':
          return const Color(0xFFFFC107);
        case 'D':
          return const Color(0xFFFF9800);
        case 'F':
          return const Color(0xFFF44336);
        default:
          return context.appColors.primary;
      }
    }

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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Financial Health Score',
                            style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                        const InfoTooltipButton(
                          text:
                              'A holistic measure of your financial behavior based on your budget, spending consistency, and logging habits.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(hb.summary,
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: getGradeColor(hb.grade).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(hb.grade,
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: getGradeColor(hb.grade))),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: SizedBox(
              width: 140,
              height: 140,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: insight.healthScore / 100,
                    strokeWidth: 14,
                    backgroundColor: context.appColors.outlineVariant.withValues(alpha: 0.3),
                    color: getGradeColor(hb.grade),
                    strokeCap: StrokeCap.round,
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${insight.healthScore}',
                          style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface)
                              .copyWith(fontWeight: FontWeight.bold, fontSize: 36),
                        ),
                        Text(
                          '/ 100',
                          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(child: SubScoreBar(label: 'Budget Adherence', score: hb.budgetAdherence)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: SubScoreBar(label: 'Logging Consistency', score: hb.loggingConsistency)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: SubScoreBar(label: 'Spend Consistency', score: hb.spendConsistency)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: SubScoreBar(label: 'Monthly Trend', score: hb.monthlyTrend)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: SubScoreBar(label: 'Budget Coverage', score: hb.budgetCoverage)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: hb.streak >= 2
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9800).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('🔥 ${hb.streak}-day streak',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class SubScoreBar extends StatelessWidget {
  final String label;
  final double score;

  const SubScoreBar({super.key, required this.label, required this.score});

  String _getTooltip(String lbl) {
    switch (lbl) {
      case 'Budget Adherence':
        return 'How well you stuck to your planned budgets.';
      case 'Logging Consistency':
        return 'How frequently and reliably you track your expenses.';
      case 'Spend Consistency':
        return 'How regular your spending is without extreme spikes.';
      case 'Monthly Trend':
        return 'How this month compares to your recent average.';
      default:
        return 'More details about $lbl.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis),
            ),
            InfoTooltipButton(text: _getTooltip(label)),
          ],
        ),
        Text('${score.toStringAsFixed(0)}%',
            style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.pill,
          child: LinearProgressIndicator(
            value: (score / 100).clamp(0.0, 1.0),
            minHeight: 6,
            color: context.appColors.primary,
            backgroundColor: context.appColors.surfaceVariant,
          ),
        ),
      ],
    );
  }
}
