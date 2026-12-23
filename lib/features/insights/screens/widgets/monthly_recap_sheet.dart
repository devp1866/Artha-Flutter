import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/providers/currency_provider.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../categories/providers/category_provider.dart';
import '../../models/monthly_recap.dart';

/// Compact dismissible banner prompting the user to inspect their monthly wrap-up.
class MonthlyRecapBanner extends ConsumerWidget {
  final MonthlyRecap recap;
  final bool isNewWindow;
  final VoidCallback onOpen;
  final VoidCallback? onDismiss;

  const MonthlyRecapBanner({
    super.key,
    required this.recap,
    required this.isNewWindow,
    required this.onOpen,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.primaryContainer.withValues(alpha: 0.22),
            colors.secondaryContainer.withValues(alpha: 0.16),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: AppRadius.lgAll,
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: () {
            AppHaptics.lightImpact();
            onOpen();
          },
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.15),
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Icon(
                    Icons.summarize_rounded,
                    color: colors.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            isNewWindow
                                ? '${recap.shortMonthLabel.toUpperCase()} WRAP-UP READY'
                                : '${recap.shortMonthLabel.toUpperCase()} DIGEST',
                            style: AppTextStyles.labelCaps(color: colors.primary)
                                .copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (recap.budgetDelta != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: (!recap.budgetDelta!.isNegative
                                        ? const Color(0xFF10B981)
                                        : colors.error)
                                    .withValues(alpha: 0.15),
                                borderRadius: AppRadius.pill,
                              ),
                              child: Text(
                                !recap.budgetDelta!.isNegative
                                    ? 'Under Budget'
                                    : 'Over Budget',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: !recap.budgetDelta!.isNegative
                                      ? const Color(0xFF10B981)
                                      : colors.error,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${recap.monthLabel}: ${formatCurrency(recap.totalSpent, currencyCode)}',
                        style: AppTextStyles.titleSm(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${recap.transactionCount} transactions • Tap for full breakdown & share',
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDismiss,
                  )
                else
                  Icon(Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shareable bottom sheet rendering the Monthly Wrap-Up Digest.
class MonthlyRecapSheet extends ConsumerStatefulWidget {
  final MonthlyRecap recap;

  const MonthlyRecapSheet({super.key, required this.recap});

  static Future<void> show(BuildContext context, MonthlyRecap recap) {
    AppHaptics.selectionClick();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MonthlyRecapSheet(recap: recap),
    );
  }

  @override
  ConsumerState<MonthlyRecapSheet> createState() => _MonthlyRecapSheetState();
}

class _MonthlyRecapSheetState extends ConsumerState<MonthlyRecapSheet> {
  final _screenshotController = ScreenshotController();
  bool _isSharing = false;

  Future<void> _shareCard() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    AppHaptics.mediumImpact();

    try {
      final bytes = await _screenshotController.capture(
        delay: const Duration(milliseconds: 20),
        pixelRatio: 3.0,
      );
      if (bytes == null) throw Exception('Failed to render recap card');
      final dir = await getTemporaryDirectory();
      final slug = widget.recap.monthLabel.toLowerCase().replaceAll(' ', '_');
      final file = File('${dir.path}/artha_recap_$slug.png');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'My ${widget.recap.monthLabel} Financial Wrap-Up on Artha',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to share recap: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final recap = widget.recap;
    final catNotifier = ref.watch(categoryProvider.notifier);

    final topCat = recap.topCategoryId != null
        ? catNotifier.byId(recap.topCategoryId!)
        : null;
    final mover = recap.biggestIncrease ?? recap.biggestDrop;
    final moverCat =
        mover != null ? catNotifier.byId(mover.categoryId) : null;

    final momPct = recap.momPercentChange;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: AppRadius.pill,
                ),
              ),
            ),
            Screenshot(
              controller: _screenshotController,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.surfaceContainer,
                      colors.surfaceContainerHigh,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MONTHLY WRAP-UP',
                              style: AppTextStyles.labelCaps(
                                      color: colors.primary)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              recap.monthLabel,
                              style: AppTextStyles.titleLg(
                                  color: colors.onSurface),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.14),
                            borderRadius: AppRadius.pill,
                          ),
                          child: Text(
                            'ARTHA',
                            style: AppTextStyles.labelCaps(
                                    color: colors.primary)
                                .copyWith(
                                    fontWeight: FontWeight.w800, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      formatCurrency(recap.totalSpent, currencyCode),
                      style: AppTextStyles.dataMonoHero(
                          color: colors.primaryContainer),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '${recap.transactionCount} transactions • Avg ${formatCurrency(recap.avgDailySpend, currencyCode)}/day',
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                    if (momPct != null || recap.budgetDelta != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (recap.budgetDelta != null)
                            _HighlightPill(
                              icon: !recap.budgetDelta!.isNegative
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.warning_amber_rounded,
                              label: !recap.budgetDelta!.isNegative
                                  ? '${formatCurrency(recap.budgetDelta!, currencyCode)} under budget'
                                  : '${formatCurrency(-recap.budgetDelta!, currencyCode)} over budget',
                              color: !recap.budgetDelta!.isNegative
                                  ? const Color(0xFF10B981)
                                  : colors.error,
                            ),
                          if (momPct != null)
                            _HighlightPill(
                              icon: momPct <= 0
                                  ? Icons.trending_down_rounded
                                  : Icons.trending_up_rounded,
                              label:
                                  '${momPct >= 0 ? '+' : ''}${momPct.toStringAsFixed(0)}% vs prior month',
                              color: momPct <= 0
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        if (topCat != null)
                          Expanded(
                            child: _MetricTile(
                              label: 'TOP CATEGORY',
                              value: topCat.name,
                              subvalue: formatCurrency(
                                  recap.topCategorySpend, currencyCode),
                              accent: topCat.color,
                            ),
                          ),
                        if (topCat != null && moverCat != null)
                          const SizedBox(width: AppSpacing.md),
                        if (moverCat != null && mover != null)
                          Expanded(
                            child: _MetricTile(
                              label: mover.delta.isPositive
                                  ? 'BIGGEST INCREASE'
                                  : 'BIGGEST DROP',
                              value: moverCat.name,
                              subvalue:
                                  '${!mover.delta.isNegative ? '+' : '-'}${formatCurrency(mover.delta.abs(), currencyCode)}',
                              accent: mover.delta.isPositive
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                      ],
                    ),
                    if (recap.noSpendDays != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest
                              .withValues(alpha: 0.7),
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.event_available_rounded,
                                size: 18, color: colors.secondary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${recap.noSpendDays} zero-spend ${recap.noSpendDays == 1 ? 'day' : 'days'} recorded (${recap.activeLoggingDays}/${recap.daysInMonth} days active)',
                                style: AppTextStyles.bodySm(
                                    color: colors.onSurface),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _isSharing ? null : _shareCard,
                    icon: _isSharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded, size: 18),
                    label: Text(_isSharing ? 'Preparing…' : 'Share Recap Card'),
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

class _HighlightPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HighlightPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadius.pill,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.labelCaps(color: color)
                .copyWith(fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String subvalue;
  final Color accent;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.subvalue,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest.withValues(alpha: 0.7),
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)
                .copyWith(fontSize: 9.5),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTextStyles.titleSm(color: colors.onSurface)
                .copyWith(fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            subvalue,
            style: AppTextStyles.dataMono(color: accent)
                .copyWith(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
