import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../ledger/models/ledger_entry.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

// Provider to fetch ledger entries for the year
final yearlyLedgerProvider = FutureProvider.family<List<LedgerEntry>, int>((ref, year) async {
  final repo = ref.watch(ledgerRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];
  
  final allEntries = await repo.fetchAllEntries(userId);
  return allEntries.where((e) => e.date.year == year).toList();
});

class YearInReviewScreen extends ConsumerStatefulWidget {
  final int year;

  const YearInReviewScreen({super.key, required this.year});

  @override
  ConsumerState<YearInReviewScreen> createState() => _YearInReviewScreenState();
}

class _YearInReviewScreenState extends ConsumerState<YearInReviewScreen> {
  final _pageController = PageController();
  final _screenshotController = ScreenshotController();
  int _currentPage = 0;
  bool _isSharing = false;
  late int _selectedYear;

  @override
  void initState() {
    super.initState();
    _selectedYear = widget.year;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    setState(() => _isSharing = true);
    try {
      final image = await _screenshotController.capture(
        delay: const Duration(milliseconds: 10),
        pixelRatio: 3.0,
      );
      if (image == null) throw Exception('Failed to capture image');

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/artha_review_$_selectedYear.png');
      await file.writeAsBytes(image);

      await Share.shareXFiles([XFile(file.path)], text: 'My Artha $_selectedYear Year in Review!');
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
    final ledgerAsync = ref.watch(yearlyLedgerProvider(_selectedYear));

    return Scaffold(
      backgroundColor: context.appColors.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: DropdownButton<int>(
          value: _selectedYear,
          dropdownColor: context.appColors.surfaceContainerHigh,
          underline: const SizedBox(),
          icon: Icon(Icons.expand_more_rounded, color: context.appColors.onSurface),
          style: AppTextStyles.titleMd(color: context.appColors.onSurface),
          items: List.generate(5, (index) {
            final y = DateTime.now().year - index;
            return DropdownMenuItem(
              value: y,
              child: Text(y.toString()),
            );
          }),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedYear = val;
                _currentPage = 0;
              });
              if (_pageController.hasClients) {
                _pageController.jumpToPage(0);
              }
            }
          },
        ),
        leading: IconButton(
          tooltip: 'Close',
          icon: Icon(Icons.close_rounded, color: context.appColors.onSurface),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go(AppRoutes.analytics);
            }
          },
        ),
      ),
      extendBodyBehindAppBar: true,
      body: allAsync.when(
        loading: () => const SafeArea(child: ListShimmer(count: 3, itemHeight: 160)),
        error: (e, _) => AppErrorView(
          message: 'Unable to load your year in review.',
          onRetry: () => ref.invalidate(allExpensesProvider),
        ),
        data: (expenses) {
          final thisYear = expenses.where((e) => e.date.year == _selectedYear).toList();
          final lastYear = expenses.where((e) => e.date.year == _selectedYear - 1).toList();

          if (thisYear.isEmpty) {
            return Center(
              child: Text('No data for $_selectedYear', style: AppTextStyles.titleMd(color: context.appColors.onSurfaceVariant)),
            );
          }

          final ledgerEntries = ledgerAsync.valueOrNull ?? [];
          final cards = _buildNarrativeCards(context, thisYear, lastYear, ledgerEntries);

          return SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (idx) => setState(() => _currentPage = idx),
                    itemCount: cards.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                        child: Center(child: cards[index]),
                      );
                    },
                  ),
                ),
                // Swipe Indicator
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(cards.length, (index) {
                      final isActive = index == _currentPage;
                      return AnimatedContainer(
                        duration: AppMotion.of(context, AppMotion.medium),
                        curve: AppMotion.curveOf(context, AppMotion.standard),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: isActive ? 24 : 8,
                        decoration: BoxDecoration(
                          color: isActive ? context.appColors.primary : context.appColors.outlineVariant,
                          borderRadius: AppRadius.pill,
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildNarrativeCards(BuildContext context, List<Expense> thisYear, List<Expense> lastYear, List<LedgerEntry> ledgerEntries) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);
    String fmtWhole(Money val) =>
        formatCurrencyWhole(val, currencyCode, isMasked: isMasked);
    
    // Total Spent
    final totalSpent = Money.sum(thisYear.map((e) => e.amount));
    final perDay = totalSpent.divideByInt(365); // Simplify to 365

    // Top Category
    final catTotals = <String, Money>{};
    for (var e in thisYear) {
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? Money.zero) + e.amount;
    }
    final topCatEntry = catTotals.entries.reduce((a, b) => a.value > b.value ? a : b);
    final topCategory = ref.read(categoryProvider.notifier).byId(topCatEntry.key);
    final topCatPct = totalSpent.isPositive ? topCatEntry.value.ratioTo(totalSpent) * 100 : 0.0;

    // Biggest Expense
    final biggestExpense = thisYear.reduce((a, b) => a.amount > b.amount ? a : b);

    // Busiest Month
    final monthlyTotals = List.filled(12, Money.zero);
    final monthlyCatTotals = List.generate(12, (_) => <String, Money>{});
    for (var e in thisYear) {
      final mIdx = e.date.month - 1;
      monthlyTotals[mIdx] = monthlyTotals[mIdx] + e.amount;
      monthlyCatTotals[mIdx][e.categoryId] =
          (monthlyCatTotals[mIdx][e.categoryId] ?? Money.zero) + e.amount;
    }
    int busiestMonthIdx = 0;
    Money maxMonthVal = Money.zero;
    for (int i = 0; i < 12; i++) {
      if (monthlyTotals[i] > maxMonthVal) {
        maxMonthVal = monthlyTotals[i];
        busiestMonthIdx = i;
      }
    }
    final busiestMonthStr = DateFormat('MMMM').format(DateTime(2000, busiestMonthIdx + 1));
    String dominantCatStr = '';
    if (monthlyCatTotals[busiestMonthIdx].isNotEmpty) {
      final dom = monthlyCatTotals[busiestMonthIdx].entries.reduce((a, b) => a.value > b.value ? a : b);
      if (dom.value > maxMonthVal.multiplyByRatio(0.4)) {
        dominantCatStr = 'driven heavily by ${ref.read(categoryProvider.notifier).byId(dom.key).name}';
      }
    }

    // YoY
    final totalLastYear = Money.sum(lastYear.map((e) => e.amount));
    double? yoy;
    if (totalLastYear.isPositive) {
      yoy = (totalSpent - totalLastYear).ratioTo(totalLastYear) * 100;
    }

    // Personality (Consistent vs Spontaneous)
    String mostConsistent = 'Unknown';
    String mostSpontaneous = 'Unknown';
    double minCov = double.infinity;
    int maxUnique = 0;

    catTotals.forEach((catId, total) {
      // For consistency: find months active and variance (ratio math uses chart doubles)
      final monthValues = <double>[];
      for (int i = 0; i < 12; i++) {
        if (monthlyCatTotals[i].containsKey(catId)) {
          monthValues.add(monthlyCatTotals[i][catId]!.toChartDouble());
        } else {
          monthValues.add(0);
        }
      }
      final activeMonths = monthValues.where((v) => v > 0).length;
      if (activeMonths >= 6) {
        final mean = monthValues.reduce((a, b) => a + b) / 12;
        final variance = monthValues.map((v) => pow(v - mean, 2)).reduce((a, b) => a + b) / 12;
        final stdDev = sqrt(variance);
        final cov = stdDev / mean; // Coefficient of Variation
        if (cov < minCov) {
          minCov = cov;
          mostConsistent = ref.read(categoryProvider.notifier).byId(catId).name;
        }
      }

      // For spontaneous: count unique amounts
      final amounts = thisYear.where((e) => e.categoryId == catId).map((e) => e.amount).toSet();
      if (amounts.length > maxUnique) {
        maxUnique = amounts.length;
        mostSpontaneous = ref.read(categoryProvider.notifier).byId(catId).name;
      }
    });
    if (mostConsistent == 'Unknown' && catTotals.isNotEmpty) {
      mostConsistent = ref.read(categoryProvider.notifier).byId(catTotals.keys.first).name; // fallback
    }

    // Ledger Summary
    Money totalLent = Money.zero;
    Money totalBorrowed = Money.zero;
    for (var e in ledgerEntries) {
      if (e.direction == LedgerDirection.owedToMe) {
        totalLent += e.amount;
      } else {
        totalBorrowed += e.amount;
      }
    }
    final netLedger = totalLent - totalBorrowed;

    // Heatmap (Day of Week)
    final dowTotals = List.filled(7, Money.zero);
    for (var e in thisYear) {
      // weekday is 1..7 (Mon..Sun)
      dowTotals[e.date.weekday - 1] = dowTotals[e.date.weekday - 1] + e.amount;
    }
    final maxDow = dowTotals.reduce((a, b) => a >= b ? a : b);
    int maxDowIdx = 0;
    for(int i=0; i<7; i++) {
      if(dowTotals[i] == maxDow) maxDowIdx = i;
    }
    final dowNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final topDowName = dowNames[maxDowIdx];

    // Cards list
    final List<Widget> cards = [];

    // Card 1: Total Spend
    cards.add(_NarrativeCard(
      icon: Icons.auto_awesome_rounded,
      iconColor: colors.primary,
      title: 'In $_selectedYear,\nyou spent',
      highlightValue: totalSpent.toChartDouble(),
      formatHighlight: (v) => fmtWhole(Money.fromDouble(v)),
      subtitle: "That's about ${fmtWhole(perDay)} per day.",
    ));

    // Card 2: Top Category
    cards.add(_NarrativeCard(
      icon: topCategory.icon,
      iconColor: topCategory.color,
      title: 'Your top category was',
      highlightText: topCategory.name,
      subtitle: '${topCatPct.toStringAsFixed(1)}% of your total spending.',
    ));

    // Card 3: Biggest Expense
    cards.add(_NarrativeCard(
      icon: Icons.receipt_long_rounded,
      iconColor: colors.error,
      title: 'Your single biggest expense',
      highlightValue: biggestExpense.amount.toChartDouble(),
      formatHighlight: (v) => fmtWhole(Money.fromDouble(v)),
      subtitle: 'On ${DateFormat('MMMM d').format(biggestExpense.date)} for ${ref.read(categoryProvider.notifier).byId(biggestExpense.categoryId).name}.\n${biggestExpense.note ?? ''}',
    ));

    // Card 4: Busiest Month
    cards.add(_NarrativeCard(
      icon: Icons.calendar_today_rounded,
      iconColor: colors.secondary,
      title: 'Your busiest month was',
      highlightText: busiestMonthStr,
      subtitle: 'You spent ${fmtWhole(maxMonthVal)}.\n$dominantCatStr',
    ));

    // Card 5: YoY
    if (yoy != null) {
      final isUp = yoy > 0;
      cards.add(_NarrativeCard(
        icon: isUp ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        iconColor: isUp ? colors.error : colors.primary,
        title: 'Compared to ${_selectedYear - 1},',
        highlightValue: yoy.abs(),
        formatHighlight: (v) => '${isUp ? 'Up' : 'Down'} ${v.toStringAsFixed(1)}%',
        subtitle: 'in overall spending.',
      ));
    }

    // Card 6: Personality
    cards.add(Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppTheme.cardShadowFor(colors),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.psychology_rounded, size: 48, color: colors.tertiary),
          const SizedBox(height: AppSpacing.lg),
          Text('Your Spending Personality', style: AppTextStyles.titleMd(color: colors.onSurface), textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xl),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('Most Consistent', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(mostConsistent, style: AppTextStyles.headlineLgMobile(color: colors.primary), textAlign: TextAlign.center),
                  ],
                ),
              ),
              Container(width: 1, height: 60, color: colors.outlineVariant),
              Expanded(
                child: Column(
                  children: [
                    Text('Most Spontaneous', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(mostSpontaneous, style: AppTextStyles.headlineLgMobile(color: colors.secondary), textAlign: TextAlign.center),
                  ],
                ),
              ),
            ],
          )
        ],
      ),
    ));

    // Card 7: Heatmap
    cards.add(Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppTheme.cardShadowFor(colors),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.view_week_rounded, size: 48, color: colors.primary),
          const SizedBox(height: AppSpacing.lg),
          Text('You spend the most on', style: AppTextStyles.titleMd(color: colors.onSurface), textAlign: TextAlign.center),
          Text('${topDowName}s', style: AppTextStyles.headlineLg(color: colors.primary), textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xl),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(7, (index) {
              final val = dowTotals[index];
              final intensity = maxDow.isZero ? 0.0 : val.ratioTo(maxDow);
              // Mon=0, Sun=6
              final dayInitial = ['M','T','W','T','F','S','S'][index];
              return Column(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.1 + (0.9 * intensity)),
                      borderRadius: AppRadius.smAll,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(dayInitial, style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                ],
              );
            }),
          )
        ],
      ),
    ));

    // Card 8: Ledger
    if (ledgerEntries.isNotEmpty) {
      cards.add(Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: AppRadius.lgAll,
          boxShadow: AppTheme.cardShadowFor(colors),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.handshake_rounded, size: 48, color: colors.secondary),
            const SizedBox(height: AppSpacing.lg),
            Text('Ledger Activity', style: AppTextStyles.titleMd(color: colors.onSurface), textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.xl),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Column(
                  children: [
                    Text('You Lent', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                    _AnimatedCountText(
                      value: totalLent.toChartDouble(),
                      format: (v) => fmtWhole(Money.fromDouble(v)),
                      style: AppTextStyles.headlineLgMobile(color: colors.secondaryContainer),
                    ),
                  ],
                ),
                Column(
                  children: [
                    Text('You Borrowed', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                    _AnimatedCountText(
                      value: totalBorrowed.toChartDouble(),
                      format: (v) => fmtWhole(Money.fromDouble(v)),
                      style: AppTextStyles.headlineLgMobile(color: colors.tertiaryContainer),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: !netLedger.isNegative ? colors.secondaryContainer.withValues(alpha:0.2) : colors.tertiaryContainer.withValues(alpha:0.2),
                borderRadius: AppRadius.pill,
              ),
              child: Text(
                !netLedger.isNegative ? 'Net: +${fmtWhole(netLedger)}' : 'Net: -${fmtWhole(netLedger.abs())}',
                style: AppTextStyles.titleMd(color: !netLedger.isNegative ? colors.secondaryContainer : colors.tertiaryContainer),
              ),
            )
          ],
        ),
      ));
    }

    // Card 9: Shareable Summary
    cards.add(Screenshot(
      controller: _screenshotController,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: AppRadius.lgAll,
          boxShadow: AppTheme.indigoGlowFor(colors),
          border: Border.all(color: colors.primary.withValues(alpha: 0.3), width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 28),
                const SizedBox(width: AppSpacing.sm),
                Text('Artha Review', style: AppTextStyles.headlineLgMobile(color: colors.primary)),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_selectedYear.toString(), style: AppTextStyles.displayLg(color: colors.onSurface).copyWith(fontSize: 48, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: AppSpacing.xl),
            
            _SummaryRow(label: 'Total Spent', value: fmtWhole(totalSpent), color: colors.onSurface),
            const SizedBox(height: AppSpacing.md),
            _SummaryRow(label: 'Top Category', value: topCategory.name, color: topCategory.color),
            const SizedBox(height: AppSpacing.md),
            _SummaryRow(label: 'Biggest Expense', value: fmtWhole(biggestExpense.amount), color: colors.error),
            const SizedBox(height: AppSpacing.md),
            if (yoy != null)
              _SummaryRow(label: 'Vs Last Year', value: '${yoy > 0 ? '+' : '-'}${yoy.abs().toStringAsFixed(1)}%', color: yoy > 0 ? colors.error : colors.primary),
            
            const SizedBox(height: AppSpacing.xxl),
            FilledButton.icon(
              onPressed: _isSharing ? null : _share,
              icon: _isSharing ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimaryContainer)) : const Icon(Icons.ios_share_rounded),
              label: const Text('Share Summary'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    ));

    return cards;
  }
}

class _NarrativeCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final double? highlightValue;
  final String? highlightText;
  final String Function(double)? formatHighlight;
  final String subtitle;

  const _NarrativeCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.highlightValue,
    this.highlightText,
    this.formatHighlight,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppTheme.cardShadowFor(colors),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: iconColor.withValues(alpha: 0.15),
            ),
            child: Icon(icon, size: 48, color: iconColor),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            title,
            style: AppTextStyles.headlineLgMobile(color: colors.onSurface),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          if (highlightValue != null)
            _AnimatedCountText(
              value: highlightValue!,
              format: formatHighlight!,
              style: AppTextStyles.displayLg(color: iconColor).copyWith(fontSize: 48),
            )
          else if (highlightText != null)
            Text(
              highlightText!,
              style: AppTextStyles.displayLg(color: iconColor).copyWith(fontSize: 48),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            subtitle,
            style: AppTextStyles.titleMd(color: colors.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _AnimatedCountText extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle style;

  const _AnimatedCountText({
    required this.value,
    required this.format,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    final tabularStyle = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final finalText = format(value);

    if (AppMotion.reduced(context)) {
      return Semantics(
        label: finalText,
        excludeSemantics: true,
        child: Text(
          finalText,
          style: tabularStyle,
          textAlign: TextAlign.center,
        ),
      );
    }

    return Semantics(
      label: finalText,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value),
        duration: AppMotion.of(context, AppMotion.counter),
        curve: AppMotion.curveOf(context, AppMotion.standard),
        builder: (context, val, child) {
          return Text(
            format(val),
            style: tabularStyle,
            textAlign: TextAlign.center,
          );
        },
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryRow({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTextStyles.titleMd(color: colors.onSurfaceVariant)),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value, 
            style: AppTextStyles.headlineLgMobile(color: color),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}

