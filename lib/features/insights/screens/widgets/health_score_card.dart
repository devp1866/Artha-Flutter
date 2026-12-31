import 'package:flutter/material.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/info_tooltip_button.dart';
import '../../models/insight_data.dart';

class HealthScoreCard extends StatelessWidget {
  final InsightData insight;
  final int? previousMonthScore;

  const HealthScoreCard({
    super.key,
    required this.insight,
    this.previousMonthScore,
  });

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

    final int? scoreDelta = previousMonthScore != null
        ? insight.healthScore - previousMonthScore!
        : null;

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
                            style: AppTextStyles.titleMd(
                                color: context.appColors.onSurface)),
                        const InfoTooltipButton(
                          text:
                              'A holistic measure of your financial behavior based on your budget, spending consistency, and logging habits.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(hb.summary,
                        style: AppTextStyles.bodySm(
                            color: context.appColors.onSurfaceVariant)),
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
            child: RepaintBoundary(
              child: SizedBox(
                width: 140,
                height: 140,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    end: (insight.healthScore / 100).clamp(0.0, 1.0),
                  ),
                  duration: AppMotion.of(context, AppMotion.counter),
                  curve: AppMotion.curveOf(context, AppMotion.standard),
                  builder: (context, progress, _) {
                    final displayedScore = (progress * 100).round();
                    return Semantics(
                      label: 'Financial health score ${insight.healthScore} out of 100, grade ${hb.grade}',
                      excludeSemantics: true,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 14,
                            backgroundColor: context.appColors.outlineVariant
                                .withValues(alpha: 0.3),
                            color: getGradeColor(hb.grade),
                            strokeCap: StrokeCap.round,
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$displayedScore',
                                  style: AppTextStyles.headlineLgMobile(
                                    color: context.appColors.onSurface,
                                  ).copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 36,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  '/ 100',
                                  style: AppTextStyles.labelCaps(
                                    color: context.appColors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // Quiet Financial Momentum & Continuity Strip (Health Score Card only)
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              alignment: WrapAlignment.center,
              children: [
                if (scoreDelta != null)
                  _MomentumBadge(
                    icon: scoreDelta > 0
                        ? Icons.trending_up_rounded
                        : (scoreDelta < 0
                            ? Icons.trending_down_rounded
                            : Icons.trending_flat_rounded),
                    label: scoreDelta > 0
                        ? '+$scoreDelta pts vs last month'
                        : (scoreDelta < 0
                            ? '$scoreDelta pts vs last month'
                            : 'Steady vs last month'),
                    color: scoreDelta > 0
                        ? const Color(0xFF10B981)
                        : (scoreDelta < 0
                            ? const Color(0xFFF59E0B)
                            : context.appColors.onSurfaceVariant),
                  ),
                _MomentumBadge(
                  icon: Icons.bolt_rounded,
                  label: hb.streak >= 5
                      ? '${hb.streak}-day streak (+3 bonus active)'
                      : (hb.streak >= 2
                          ? '${hb.streak}-day streak • ${5 - hb.streak}d to +3 bonus'
                          : 'Log 5+ consecutive days for +3 bonus'),
                  color: hb.streak >= 5
                      ? const Color(0xFF10B981)
                      : (hb.streak >= 2
                          ? const Color(0xFFF59E0B)
                          : context.appColors.onSurfaceVariant),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                  child: SubScoreBar(
                      label: 'Budget Adherence', score: hb.budgetAdherence)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                  child: SubScoreBar(
                      label: 'Logging Consistency',
                      score: hb.loggingConsistency)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                  child: SubScoreBar(
                      label: 'Spend Consistency', score: hb.spendConsistency)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                  child: SubScoreBar(
                      label: 'Monthly Trend', score: hb.monthlyTrend)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                  child: SubScoreBar(
                      label: 'Budget Coverage', score: hb.budgetCoverage)),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ],
      ),
    );
  }
}

class _MomentumBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MomentumBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: AppRadius.pill,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.labelCaps(color: color).copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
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
      case 'Budget Coverage':
        return 'Share of your spending backed by active category budgets.';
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
                  style: AppTextStyles.labelCaps(
                      color: context.appColors.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis),
            ),
            InfoTooltipButton(text: _getTooltip(label)),
          ],
        ),
        Text(
          '${score.toStringAsFixed(0)}%',
          style: AppTextStyles.labelCaps(
            color: context.appColors.onSurfaceVariant,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.pill,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: (score / 100).clamp(0.0, 1.0)),
            duration: AppMotion.of(context, AppMotion.counter),
            curve: AppMotion.curveOf(context, AppMotion.standard),
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 6,
              color: context.appColors.primary,
              backgroundColor: context.appColors.surfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
