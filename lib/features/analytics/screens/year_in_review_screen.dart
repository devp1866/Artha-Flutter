import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/categories/app_categories.dart';
import '../../expenses/providers/expense_provider.dart';

class YearInReviewScreen extends ConsumerStatefulWidget {
  final int year;

  const YearInReviewScreen({super.key, required this.year});

  @override
  ConsumerState<YearInReviewScreen> createState() => _YearInReviewScreenState();
}

class _YearInReviewScreenState extends ConsumerState<YearInReviewScreen> {
  final _screenshotController = ScreenshotController();
  bool _isSharing = false;

  Future<void> _share() async {
    setState(() => _isSharing = true);
    try {
      final image = await _screenshotController.capture(
        delay: const Duration(milliseconds: 10),
        pixelRatio: 3.0,
      );
      if (image == null) throw Exception('Failed to capture image');

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/artha_review_${widget.year}.png');
      await file.writeAsBytes(image);

      await Share.shareXFiles([XFile(file.path)], text: 'My Artha ${widget.year} Year in Review!');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error sharing: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allAsync = ref.watch(allExpensesProvider);

    return Scaffold(
      backgroundColor: context.appColors.surface,
      appBar: AppBar(
        title: Text('${widget.year} in Review'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSharing ? null : _share,
        icon: _isSharing ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: context.appColors.onPrimaryContainer)) : const Icon(Icons.ios_share_rounded),
        label: const Text('Share'),
        backgroundColor: context.appColors.primaryContainer,
      ),
      body: allAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (expenses) {
          final thisYear = expenses.where((e) => e.date.year == widget.year).toList();
          final lastYear = expenses.where((e) => e.date.year == widget.year - 1).toList();

          if (thisYear.isEmpty) {
            return Center(
              child: Text('No data for ${widget.year}', style: AppTextStyles.titleMd(color: context.appColors.onSurfaceVariant)),
            );
          }

          // Computations
          final totalThisYear = thisYear.fold(0.0, (s, e) => s + e.amount);
          final totalLastYear = lastYear.fold(0.0, (s, e) => s + e.amount);

          double? yoy;
          if (totalLastYear > 0) {
            yoy = ((totalThisYear - totalLastYear) / totalLastYear) * 100;
          }

          // Top Category
          final catTotals = <String, double>{};
          for (var e in thisYear) {
            catTotals[e.categoryId] = (catTotals[e.categoryId] ?? 0) + e.amount;
          }
          final topCatEntry = catTotals.entries.reduce((a, b) => a.value > b.value ? a : b);
          final topCategory = AppCategories.byId(topCatEntry.key);

          // Biggest Expense
          final biggestExpense = thisYear.reduce((a, b) => a.amount > b.amount ? a : b);

          // Month by month
          final monthlyTotals = List.filled(12, 0.0);
          for (var e in thisYear) {
            monthlyTotals[e.date.month - 1] += e.amount;
          }
          final maxMonthVal = monthlyTotals.reduce((a, b) => a > b ? a : b);

          // Additional Stats
          final avgMonthly = totalThisYear / 12;
          final totalTransactions = thisYear.length;
          
          final monthsWithTransactions = monthlyTotals.asMap().entries.where((e) => e.value > 0).toList();
          final busiestMonthIdx = monthsWithTransactions.isNotEmpty 
              ? monthsWithTransactions.reduce((a, b) => a.value > b.value ? a : b).key 
              : 0;
          final lowestMonthIdx = monthsWithTransactions.isNotEmpty 
              ? monthsWithTransactions.reduce((a, b) => a.value < b.value ? a : b).key 
              : 0;
          
          final busiestMonthStr = DateFormat('MMM').format(DateTime(2000, busiestMonthIdx + 1));
          final lowestMonthStr = DateFormat('MMM').format(DateTime(2000, lowestMonthIdx + 1));

          final fmt = NumberFormat.currency(symbol: '\$');

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: Screenshot(
                controller: _screenshotController,
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxWidth: 400),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainerLow,
                    borderRadius: AppRadius.lgAll,
                    border: Border.all(color: context.appColors.primary.withValues(alpha: 0.3), width: 2),
                    boxShadow: AppTheme.indigoGlowShadow,
                  ),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: context.appColors.primary, size: 28),
                          const SizedBox(width: AppSpacing.sm),
                          Text('Artha Review', style: AppTextStyles.headlineLgMobile(color: context.appColors.primary)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(widget.year.toString(), style: AppTextStyles.headlineLg(color: context.appColors.onSurface).copyWith(fontSize: 48, fontWeight: FontWeight.bold)),
                      const SizedBox(height: AppSpacing.lg),

                      // Total Spent
                      Text('Total Spent', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                      Text(fmt.format(totalThisYear), style: AppTextStyles.headlineLg(color: context.appColors.onSurface)),
                      if (yoy != null)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: yoy > 0 ? context.appColors.errorContainer : context.appColors.secondaryContainer,
                            borderRadius: AppRadius.pill,
                          ),
                          child: Text(
                            '${yoy > 0 ? '▲' : '▼'} ${yoy.abs().toStringAsFixed(1)}% vs last year',
                            style: AppTextStyles.labelCaps(color: yoy > 0 ? context.appColors.error : context.appColors.primary),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.xl),

                      // Top Category & Biggest Expense
                      Row(
                        children: [
                          Expanded(
                            child: _StatBox(
                              label: 'Top Category',
                              icon: topCategory.icon,
                              color: topCategory.color,
                              value: topCategory.name,
                              subValue: fmt.format(topCatEntry.value),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _StatBox(
                              label: 'Biggest Expense',
                              icon: Icons.receipt_long_rounded,
                              color: context.appColors.error,
                              value: fmt.format(biggestExpense.amount),
                              subValue: biggestExpense.note ?? AppCategories.byId(biggestExpense.categoryId).name,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      
                      // Quick Stats
                      Row(
                        children: [
                          Expanded(
                            child: _StatBox(
                              label: 'Avg Monthly',
                              icon: Icons.calendar_today_rounded,
                              color: context.appColors.primary,
                              value: fmt.format(avgMonthly),
                              subValue: '$totalTransactions transactions',
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _StatBox(
                              label: 'Extremes',
                              icon: Icons.bar_chart_rounded,
                              color: context.appColors.secondary,
                              value: busiestMonthStr,
                              subValue: 'Lowest: $lowestMonthStr',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // Bar Chart
                      Text('Month by Month', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                      const SizedBox(height: AppSpacing.md),
                      SizedBox(
                        height: 120,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(12, (index) {
                            final val = monthlyTotals[index];
                            final pct = maxMonthVal == 0 ? 0.0 : val / maxMonthVal;
                            return Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (pct > 0)
                                  Container(
                                    width: 16,
                                    height: 100 * pct,
                                    decoration: BoxDecoration(
                                      color: context.appColors.primary.withValues(alpha: 0.8),
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  ['J','F','M','A','M','J','J','A','S','O','N','D'][index],
                                  style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant).copyWith(fontSize: 10),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final String value;
  final String subValue;

  const _StatBox({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
    required this.subValue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainerLowest,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 4),
              Expanded(
                child: Text(label, style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant), overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(value, style: AppTextStyles.titleMd(color: context.appColors.onSurface), overflow: TextOverflow.ellipsis),
          Text(subValue, style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
