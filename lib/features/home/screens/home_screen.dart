import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../analytics/models/budget.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../history/providers/history_paginated_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/widget_service.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/widgets/offline_sync_badge.dart';
import '../widgets/due_bills_banner.dart';
import '../widgets/missed_days_banner.dart';
import '../providers/home_layout_provider.dart';
import '../../expenses/widgets/quick_preset_strip.dart';

import '../../history/screens/widgets/transaction_action_sheet.dart';
import '../../insights/screens/widgets/category_drilldown_sheet.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/providers/user_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(monthlyExpensesProvider);

    // Request notification permission if needed (prompt new users on registration/onboarding)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService().requestPermissionIfNeeded(context);
    });

    // Central helper to keep home screen widgets synchronized with latest figures
    void syncWidget(List<Expense> expenses) {
      final total = expenses.fold(0.0, (s, e) => s + e.amount);
      final monthLabel = DateFormat('MMMM yyyy').format(ref.read(currentMonthProvider));
      final budgets = ref.read(homeBudgetsProvider).valueOrNull ?? [];
      final totalBudget = budgets.fold(0.0, (s, b) => s + b.amount);
      final remaining = (totalBudget > total) ? (totalBudget - total) : 0.0;
      final currency = ref.read(currencyProvider);
      
      WidgetService.updateMonthlyTotal(
        total: total,
        monthLabel: monthLabel,
        budgetRemaining: remaining,
        currencyCode: currency,
      );

      // Compute and sync Category Spending widget
      final Map<String, double> categoryTotals = {};
      for (final e in expenses) {
        categoryTotals[e.categoryId] = (categoryTotals[e.categoryId] ?? 0.0) + e.amount;
      }
      final categories = ref.read(categoryProvider);
      final sortedEntries = categoryTotals.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final List<Map<String, dynamic>> categoryBreakdown = [];
      for (final entry in sortedEntries) {
        final cat = categories.firstWhere(
          (c) => c.id == entry.key,
          orElse: () => const AppCategory(
            id: '',
            name: 'General',
            icon: Icons.tag_rounded,
            color: Color(0xFF8B5CF6),
            bgColor: Color(0xFF1F1F28),
          ),
        );
        final percent = total > 0 ? (entry.value / total) : 0.0;
        final colorHex = cat.color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2);
        categoryBreakdown.add({
          'name': cat.name,
          'amount': formatCurrency(entry.value, currency),
          'percent': percent,
          'color': colorHex,
        });
      }

      WidgetService.updateCategoryWidget(
        topCategories: categoryBreakdown,
        totalSpend: total,
        currencyCode: currency,
      );
    }

    // Sync Personal Ledger widget
    void syncLedger(List<PersonBalance> people) {
      double totalReceive = 0;
      double totalPay = 0;
      for (final pb in people) {
        if (pb.netBalance > 0) {
          totalReceive += pb.netBalance;
        } else if (pb.netBalance < 0) {
          totalPay += pb.netBalance.abs();
        }
      }
      final currency = ref.read(currencyProvider);
      WidgetService.updateLedgerWidget(
        netBalance: totalReceive - totalPay,
        youllGet: totalReceive,
        youOwe: totalPay,
        currencyCode: currency,
      );
    }

    // Schedule post-frame synchronization
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (expensesAsync.hasValue) {
        syncWidget(expensesAsync.value!);
      }
      final ledgerData = ref.read(ledgerPeopleProvider).valueOrNull;
      if (ledgerData != null) {
        syncLedger(ledgerData);
      }
    });

    // Keep home screen widgets updated on subsequent provider changes
    ref.listen(monthlyExpensesProvider, (_, next) {
      next.whenData(syncWidget);
    });
    ref.listen(homeBudgetsProvider, (_, next) {
      final expenses = ref.read(monthlyExpensesProvider).valueOrNull;
      if (expenses != null) {
        syncWidget(expenses);
      }
    });
    ref.listen(ledgerPeopleProvider, (_, next) {
      next.whenData(syncLedger);
    });

    final now = DateTime.now();
    final hour = now.hour;
    String greeting;
    String timeEmoji;
    List<Color> moodColors;

    if (hour >= 5 && hour < 12) {
      greeting = 'Good morning';
      timeEmoji = '🌅';
      moodColors = const [Color(0xFFF59E0B), Color(0xFFFB7185)];
    } else if (hour >= 12 && hour < 17) {
      greeting = 'Good afternoon';
      timeEmoji = '☀️';
      moodColors = const [Color(0xFF06B6D4), Color(0xFF10B981)];
    } else if (hour >= 17 && hour < 21) {
      greeting = 'Good evening';
      timeEmoji = '🌆';
      moodColors = const [Color(0xFF8B5CF6), Color(0xFFEC4899)];
    } else {
      greeting = 'Good night';
      timeEmoji = '🌙';
      moodColors = const [Color(0xFF6366F1), Color(0xFF38BDF8)];
    }

    final email = ref.watch(userEmailProvider);
    final storedName = ref.watch(displayNameProvider);
    final resolvedName = resolveGreetingName(userName: storedName, email: email);
    final displayName = resolvedName != null ? ', $resolvedName' : '';

    final expenses = expensesAsync.valueOrNull ?? [];
    final todayExpenses = expenses.where((e) =>
      e.date.year == now.year &&
      e.date.month == now.month &&
      e.date.day == now.day
    ).toList();
    final todayCount = todayExpenses.length;
    final todayTotal = todayExpenses.fold(0.0, (s, e) => s + e.amount);
    final currencyCode = ref.watch(currencyProvider);
    final isPrivacy = ref.watch(privacyModeProvider);

    final todaySubtitle = isPrivacy
      ? (todayCount == 0 ? 'No expenses yet today' : '$todayCount ${todayCount == 1 ? 'expense' : 'expenses'} today')
      : (todayCount == 0
          ? 'No expenses yet today'
          : '$todayCount ${todayCount == 1 ? 'expense' : 'expenses'} • ${formatCurrency(todayTotal, currencyCode)}');

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$greeting$displayName',
                  style: AppTextStyles.titleMd(color: context.appColors.onSurface)
                      .copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.2),
                ),
                const SizedBox(width: 4),
                Text(timeEmoji, style: const TextStyle(fontSize: 14)),
              ],
            ),
            const SizedBox(height: 1),
            Text(
              todaySubtitle,
              style: AppTextStyles.bodyXs(color: context.appColors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Customize Home Layout',
            onPressed: () {
              AppHaptics.lightImpact();
              _showHomeLayoutSheet(context);
            },
          ),
          IconButton(
            icon: Icon(
              ref.watch(privacyModeProvider)
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: ref.watch(privacyModeProvider)
                  ? context.appColors.primary
                  : context.appColors.onSurfaceVariant,
            ),
            tooltip: ref.watch(privacyModeProvider)
                ? 'Show balances'
                : 'Hide balances (Privacy Mode)',
            onPressed: () {
              AppHaptics.lightImpact();
              ref.read(privacyModeProvider.notifier).toggle();
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded),
            tooltip: 'Notifications',
            onPressed: () {
              AppHaptics.lightImpact();
              context.push(AppRoutes.notificationSettings);
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Ambient Mood Bar: 2.5px glowing gradient line that subtly reflects the time of day
          Container(
            height: 2.5,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  moodColors[0].withValues(alpha: 0.85),
                  moodColors[1].withValues(alpha: 0.85),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: moodColors[0].withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
          const OfflineSyncBadge(),
          const _MonthPill(),
          Expanded(
            child: expensesAsync.when(
              loading: () => const HomeShimmer(),
              error: (e, _) => AppErrorView(
                message: 'Unable to load expenses.',
                onRetry: () => ref.invalidate(monthlyExpensesProvider),
              ),
              data: (expenses) => expenses.isEmpty
                  ? _EmptyState(onAdd: () => context.push(AppRoutes.addExpense))
                  : _HomeContent(expenses: expenses, onAdd: () => context.push(AppRoutes.addExpense)),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Month pill  ←  October 2026  →
// =============================================================================

class _MonthPill extends ConsumerWidget {
  const _MonthPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(currentMonthProvider);
    final label = DateFormat('MMMM yyyy').format(month);
    final canGoNext = DateTime(month.year, month.month + 1).isBefore(DateTime.now());

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainerHigh,
          borderRadius: AppRadius.pill,
          border: Border.all(color: context.appColors.cardBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous month',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                AppHaptics.lightImpact();
                ref.read(currentMonthProvider.notifier).state =
                    DateTime(month.year, month.month - 1);
              },
            ),
            InkWell(
              borderRadius: AppRadius.pill,
              onTap: () async {
                AppHaptics.lightImpact();
                final newDate = await showMonthYearPicker(context, month);
                if (newDate != null) {
                  ref.read(currentMonthProvider.notifier).state = newDate;
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next month',
              visualDensity: VisualDensity.compact,
              onPressed: canGoNext
                  ? () {
                      AppHaptics.lightImpact();
                      ref.read(currentMonthProvider.notifier).state =
                          DateTime(month.year, month.month + 1);
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Main content
// =============================================================================

class _HomeContent extends ConsumerWidget {
  final List<Expense> expenses;
  final VoidCallback onAdd;

  const _HomeContent({required this.expenses, required this.onAdd});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = expenses.fold(0.0, (s, e) => s + e.amount);
    final layout = ref.watch(homeLayoutProvider);

    // Category totals
    final Map<String, double> catTotals = {};
    for (final e in expenses) {
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? 0) + e.amount;
    }
    final topCategories = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Group by date
    final Map<String, List<Expense>> byDate = {};
    for (final e in expenses) {
      final key = DateFormat('MMM d, yyyy').format(e.date);
      byDate.putIfAbsent(key, () => []).add(e);
    }

    List<Widget> buildSection(HomeSectionId id) {
      switch (id) {
        case HomeSectionId.heroSummary:
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.md,
                ),
                child: Consumer(
                  builder: (context, ref, child) {
                    final budgetsAsync = ref.watch(homeBudgetsProvider);
                    final currencyCode = ref.watch(currencyProvider);
                    return budgetsAsync.when(
                      data: (budgets) {
                        final overallBudget = budgets
                            .where((b) => b.categoryId == null)
                            .fold(0.0, (s, b) => s + b.amount);
                        return _RotatingStatCard(
                          total: total,
                          expenses: expenses,
                          budget: overallBudget,
                          currencyCode: currencyCode,
                        );
                      },
                      loading: () => const ShimmerBox.card(height: 110),
                      error: (_, __) => _RotatingStatCard(
                        total: total,
                        expenses: expenses,
                        budget: 0,
                        currencyCode: currencyCode,
                      ),
                    );
                  },
                ),
              ),
            ),
          ];
        case HomeSectionId.alerts:
          return const [
            SliverToBoxAdapter(child: DueBillsBanner()),
            SliverToBoxAdapter(child: MissedDaysBanner()),
          ];
        case HomeSectionId.topCategories:
          return [
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: topCategories.length <= 1
                    ? const SizedBox(width: double.infinity)
                    : SizedBox(
                        height: 168,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount:
                              topCategories.length > 10 ? 10 : topCategories.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: AppSpacing.md),
                          itemBuilder: (context, i) {
                            final entry = topCategories[i];
                            return _CategoryChip(
                              categoryId: entry.key,
                              amount: entry.value,
                            );
                          },
                        ),
                      ),
              ),
            ),
          ];
        case HomeSectionId.quickPresets:
          return const [
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
                child: QuickPresetStrip(allowQuickLog: true),
              ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
          ];
        case HomeSectionId.recentActivity:
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'RECENT ACTIVITY',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        context.go(AppRoutes.history);
                      },
                      child: Text(
                        'SEE ALL',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final entry in byDate.entries) ...[
              SliverToBoxAdapter(
                child: _DateHeader(label: entry.key),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final expense = entry.value[i];
                    return Dismissible(
                      key: ValueKey(expense.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: context.appColors.error,
                        child: Icon(
                          Icons.delete_outline,
                          color: context.appColors.onError,
                        ),
                      ),
                      confirmDismiss: (_) async {
                        AppHaptics.mediumImpact();
                        ref
                            .read(historyPaginatedProvider.notifier)
                            .removeOptimistically(expense);

                        final deleteFuture = ref
                            .read(expenseRepositoryProvider)
                            .delete(expense.id, userId: expense.userId);
                        ref.invalidate(monthlyExpensesProvider);
                        ref.invalidate(allExpensesProvider);
                        ref.invalidate(homeBudgetsProvider);

                        if (context.mounted) {
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Expense deleted'),
                              duration: const Duration(seconds: 3),
                              behavior: SnackBarBehavior.floating,
                              margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.mdAll,
                              ),
                              action: SnackBarAction(
                                label: 'UNDO',
                                textColor: context.appColors.primary,
                                onPressed: () async {
                                  AppHaptics.lightImpact();
                                  try {
                                    await deleteFuture;
                                  } catch (_) {}
                                  await ref
                                      .read(expenseRepositoryProvider)
                                      .insert(expense);
                                  ref
                                      .read(historyPaginatedProvider.notifier)
                                      .addOptimistically(expense);
                                  ref.invalidate(monthlyExpensesProvider);
                                  ref.invalidate(allExpensesProvider);
                                  ref.invalidate(homeBudgetsProvider);
                                },
                              ),
                            ),
                          );
                        }
                        return true;
                      },
                      child: _TransactionTile(
                        expense: expense,
                        onTap: () {
                          AppHaptics.lightImpact();
                          context.push(AppRoutes.addExpense, extra: expense);
                        },
                        onLongPress: () {
                          TransactionActionSheet.show(context, expense);
                        },
                      ),
                    );
                  },
                  childCount: entry.value.length,
                ),
              ),
            ],
          ];
      }
    }

    final dynamicSlivers = <Widget>[
      for (final section in layout.sections)
        if (section.enabled) ...buildSection(section.id),
    ];

    return RefreshIndicator(
      color: context.appColors.primaryContainer,
      backgroundColor: context.appColors.surfaceContainerHigh,
      onRefresh: () async {
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(homeBudgetsProvider);
        await ref.read(monthlyExpensesProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          if (dynamicSlivers.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.dashboard_customize_outlined,
                      size: 42,
                      color: context.appColors.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'All Home sections are hidden',
                      style: AppTextStyles.titleMd(
                        color: context.appColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: () => _showHomeLayoutSheet(context),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('Customize Dashboard'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...dynamicSlivers,

          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }
}

// =============================================================================
// Hero card — total spent + budget bar
// =============================================================================

class _RotatingStatCard extends ConsumerStatefulWidget {
  final double total;
  final List<Expense> expenses;
  final double budget;
  final String currencyCode;
  const _RotatingStatCard({
    required this.total,
    required this.expenses,
    required this.budget,
    required this.currencyCode,
  });

  @override
  ConsumerState<_RotatingStatCard> createState() => _RotatingStatCardState();
}

class _RotatingStatCardState extends ConsumerState<_RotatingStatCard> {
  final PageController _pageController = PageController();
  Timer? _timer;
  int _currentPage = 0;
  double _prevTotal = 0;
  int? _scrubbedDay;

  @override
  void initState() {
    super.initState();
    _prevTotal = widget.total;
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _RotatingStatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.total != widget.total) {
      _prevTotal = oldWidget.total;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted || _scrubbedDay != null) return;
      int nextPage = (_currentPage + 1) % 3;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onPageChanged(int index) {
    AppHaptics.selectionClick();
    setState(() {
      _currentPage = index;
    });
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final selectedMonth = ref.watch(currentMonthProvider);
    final isCurrentMonth = selectedMonth.year == now.year && selectedMonth.month == now.month;
    final lastDayOfMonth = DateTime(selectedMonth.year, selectedMonth.month + 1, 0);
    final daysInMonth = lastDayOfMonth.day;
    final currentDay = isCurrentMonth ? now.day : daysInMonth;
    final remainingDays = isCurrentMonth ? (daysInMonth - now.day + 1).clamp(1, 31) : 1;

    final isMasked = ref.watch(privacyModeProvider);

    // Compute cumulative spending trajectory for sparkline
    final Map<int, double> dailyMap = {};
    for (final e in widget.expenses) {
      if (e.date.year == selectedMonth.year && e.date.month == selectedMonth.month) {
        dailyMap[e.date.day] = (dailyMap[e.date.day] ?? 0.0) + e.amount;
      }
    }
    final List<double> cumulativeData = [];
    double running = 0.0;
    for (int d = 1; d <= currentDay; d++) {
      running += (dailyMap[d] ?? 0.0);
      cumulativeData.add(running);
    }

    // Safe-to-Spend Pacing calculations
    final hasBudget = widget.budget > 0;
    final remainingBudget = widget.budget - widget.total;
    final isOverBudget = hasBudget && widget.total > widget.budget;
    final safePerDay = (hasBudget && !isOverBudget) ? remainingBudget / remainingDays : 0.0;
    final avgPerDay = (widget.total > 0 && currentDay > 0) ? widget.total / currentDay : 0.0;

    // Display values when scrubbed vs normal
    final double displayTotal = _scrubbedDay != null &&
            _scrubbedDay! >= 1 &&
            _scrubbedDay! <= cumulativeData.length
        ? cumulativeData[_scrubbedDay! - 1]
        : widget.total;

    // Page 1: Total spent with smooth animated counter
    final totalSpentWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _scrubbedDay != null ? 'DAY $_scrubbedDay CUMULATIVE SPEND' : 'TOTAL SPENT',
          style: AppTextStyles.labelCaps(
            color: _scrubbedDay != null ? context.appColors.secondary : context.appColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: _prevTotal, end: displayTotal),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          builder: (context, animatedVal, _) {
            return Text(
              formatCurrency(animatedVal, widget.currencyCode, isMasked: isMasked),
              style: AppTextStyles.dataMonoHero(color: context.appColors.primaryContainer),
            );
          },
        ),
      ],
    );

    // Page 2: Days left in month
    final daysLeft = isCurrentMonth ? (daysInMonth - now.day) : 0;
    final daysLeftWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'DAYS LEFT IN MONTH',
          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '$daysLeft',
          style: AppTextStyles.dataMonoHero(color: context.appColors.primaryContainer),
        ),
      ],
    );

    // Page 3: Days since last logged expense
    int daysSince = 0;
    if (widget.expenses.isNotEmpty) {
      final mostRecent = widget.expenses.reduce((a, b) => a.date.isAfter(b.date) ? a : b).date;
      daysSince = now.difference(mostRecent).inDays;
      if (daysSince < 0) daysSince = 0;
    }
    final daysSinceWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'DAYS SINCE LAST EXPENSE',
          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          widget.expenses.isNotEmpty ? '$daysSince' : 'N/A',
          style: AppTextStyles.dataMonoHero(color: context.appColors.primaryContainer),
        ),
      ],
    );

    return GestureDetector(
      onLongPress: () {
        AppHaptics.mediumImpact();
        ref.read(privacyModeProvider.notifier).toggle();
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.read(privacyModeProvider)
                  ? 'Privacy Mode enabled — Balances hidden'
                  : 'Privacy Mode disabled — Balances visible',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
        );
      },
      onDoubleTap: () {
        AppHaptics.selectionClick();
        ref.read(privacyModeProvider.notifier).toggle();
      },
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainerLow,
          borderRadius: AppRadius.card,
          border: Border.all(color: context.appColors.cardBorder),
          boxShadow: [
            BoxShadow(
              color: context.appColors.primaryContainer.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            // Top Row: Pacing status badge + Privacy Indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Safe-to-Spend Pacing Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOverBudget
                        ? context.appColors.errorContainer.withValues(alpha: 0.15)
                        : (hasBudget
                            ? context.appColors.secondaryContainer.withValues(alpha: 0.15)
                            : context.appColors.primaryContainer.withValues(alpha: 0.12)),
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: isOverBudget
                          ? context.appColors.error.withValues(alpha: 0.35)
                          : (hasBudget
                              ? context.appColors.secondary.withValues(alpha: 0.35)
                              : context.appColors.primaryContainer.withValues(alpha: 0.25)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOverBudget
                            ? Icons.warning_amber_rounded
                            : (hasBudget ? Icons.bolt_rounded : Icons.speed_rounded),
                        size: 13,
                        color: isOverBudget
                            ? context.appColors.error
                            : (hasBudget ? context.appColors.secondary : context.appColors.primary),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isOverBudget
                            ? 'Over by ${formatCurrency(-remainingBudget, widget.currencyCode, isMasked: isMasked)}'
                            : (hasBudget
                                ? '${formatCurrency(safePerDay, widget.currencyCode, isMasked: isMasked)}/day safe'
                                : 'Avg ${formatCurrency(avgPerDay, widget.currencyCode, isMasked: isMasked)}/day'),
                        style: AppTextStyles.labelCaps(
                          color: isOverBudget
                              ? context.appColors.error
                              : (hasBudget ? context.appColors.secondary : context.appColors.primary),
                        ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),

                // Privacy Indicator pill
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isMasked)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(Icons.lock_outline_rounded, size: 12, color: context.appColors.outline),
                      ),
                    Text(
                      'HOLD TO HIDE',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.outline.withValues(alpha: 0.6),
                      ).copyWith(fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.sm),

            // Rotating Headline Metrics
            SizedBox(
              height: 84,
              child: PageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: [
                  totalSpentWidget,
                  daysLeftWidget,
                  daysSinceWidget,
                ],
              ),
            ),

            // Page indicator dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(3, (index) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 5,
                  width: _currentPage == index ? 14 : 5,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? context.appColors.primary
                        : context.appColors.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),

            const SizedBox(height: AppSpacing.md),

            // Interactive Mini Cumulative Spend Sparkline
            if (cumulativeData.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Column(
                  children: [
                    if (_scrubbedDay != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: context.appColors.secondary.withValues(alpha: 0.15),
                            borderRadius: AppRadius.pill,
                            border: Border.all(
                              color: context.appColors.secondary.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.touch_app_rounded, size: 13, color: context.appColors.secondary),
                              const SizedBox(width: 5),
                              Text(
                                'Day $_scrubbedDay: ${formatCurrency(dailyMap[_scrubbedDay!] ?? 0.0, widget.currencyCode, isMasked: isMasked)} on date • ${formatCurrency(displayTotal, widget.currencyCode, isMasked: isMasked)} cumulative',
                                style: AppTextStyles.labelCaps(color: context.appColors.secondary).copyWith(fontSize: 9.5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    _SpendVelocitySparkline(
                      cumulativeSpend: cumulativeData,
                      maxBudget: widget.budget,
                      totalDays: daysInMonth,
                      currentDay: currentDay,
                      scrubbedDay: _scrubbedDay,
                      primaryColor: context.appColors.primaryContainer,
                      guideColor: context.appColors.outline,
                      accentColor: context.appColors.secondary,
                      onScrub: (day) {
                        if (_scrubbedDay != day) {
                          AppHaptics.selectionClick();
                          setState(() {
                            _scrubbedDay = day;
                          });
                        }
                      },
                      onScrubEnd: () {
                        setState(() {
                          _scrubbedDay = null;
                        });
                      },
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Day 1', style: AppTextStyles.labelCaps(color: context.appColors.outline).copyWith(fontSize: 9)),
                        Text('Scrub curve to inspect daily pace', style: AppTextStyles.labelCaps(color: context.appColors.outline.withValues(alpha: 0.6)).copyWith(fontSize: 8)),
                        Text('Day $daysInMonth', style: AppTextStyles.labelCaps(color: context.appColors.outline).copyWith(fontSize: 9)),
                      ],
                    ),
                  ],
                ),
              ),

            // Budget Progress Gauge
            if (widget.budget > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              ClipRRect(
                borderRadius: AppRadius.pill,
                child: LinearProgressIndicator(
                  value: (widget.total / widget.budget).clamp(0.0, 1.0),
                  minHeight: 6,
                  color: isOverBudget ? context.appColors.error : context.appColors.primaryContainer,
                  backgroundColor: context.appColors.surfaceVariant.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${((widget.total / widget.budget) * 100).toInt()}% of budget',
                    style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant).copyWith(fontSize: 10),
                  ),
                  Text(
                    'Budget: ${formatCurrency(widget.budget, widget.currencyCode, isMasked: isMasked)}',
                    style: AppTextStyles.labelCaps(
                      color: isOverBudget ? context.appColors.error : context.appColors.outline,
                    ).copyWith(fontSize: 10),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'No overall budget set',
                    style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant.withValues(alpha: 0.6)).copyWith(fontSize: 10),
                  ),
                  GestureDetector(
                    onTap: () {
                      AppHaptics.lightImpact();
                      context.push(AppRoutes.budgets);
                    },
                    child: Text(
                      'SET BUDGET',
                      style: AppTextStyles.labelCaps(color: context.appColors.primary).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Interactive Mini Spend Velocity Sparkline Widget & Painter
// =============================================================================

class _SpendVelocitySparkline extends StatelessWidget {
  final List<double> cumulativeSpend;
  final double maxBudget;
  final int totalDays;
  final int currentDay;
  final int? scrubbedDay;
  final ValueChanged<int>? onScrub;
  final VoidCallback? onScrubEnd;
  final Color primaryColor;
  final Color guideColor;
  final Color accentColor;

  const _SpendVelocitySparkline({
    required this.cumulativeSpend,
    required this.maxBudget,
    required this.totalDays,
    required this.currentDay,
    this.scrubbedDay,
    this.onScrub,
    this.onScrubEnd,
    required this.primaryColor,
    required this.guideColor,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) => _handleTouch(details.localPosition.dx, width),
          onHorizontalDragUpdate: (details) => _handleTouch(details.localPosition.dx, width),
          onHorizontalDragEnd: (_) => onScrubEnd?.call(),
          onHorizontalDragCancel: () => onScrubEnd?.call(),
          onTapDown: (details) => _handleTouch(details.localPosition.dx, width),
          onTapUp: (_) => onScrubEnd?.call(),
          onTapCancel: () => onScrubEnd?.call(),
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: CustomPaint(
              painter: _SpendVelocityPainter(
                cumulativeSpend: cumulativeSpend,
                maxBudget: maxBudget,
                totalDays: totalDays,
                currentDay: currentDay,
                scrubbedDay: scrubbedDay,
                primaryColor: primaryColor,
                guideColor: guideColor,
                accentColor: accentColor,
              ),
            ),
          ),
        );
      },
    );
  }

  void _handleTouch(double localX, double totalWidth) {
    if (totalWidth <= 0 || currentDay <= 0) return;
    final ratio = (localX / totalWidth).clamp(0.0, 1.0);
    final day = (ratio * currentDay).ceil().clamp(1, currentDay);
    onScrub?.call(day);
  }
}

class _SpendVelocityPainter extends CustomPainter {
  final List<double> cumulativeSpend;
  final double maxBudget;
  final int totalDays;
  final int currentDay;
  final int? scrubbedDay;
  final Color primaryColor;
  final Color guideColor;
  final Color accentColor;

  _SpendVelocityPainter({
    required this.cumulativeSpend,
    required this.maxBudget,
    required this.totalDays,
    required this.currentDay,
    this.scrubbedDay,
    required this.primaryColor,
    required this.guideColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || cumulativeSpend.isEmpty) return;

    final double highestSpend = cumulativeSpend.isNotEmpty ? cumulativeSpend.last : 0.0;
    final double ceiling = (maxBudget > highestSpend ? maxBudget : highestSpend);
    final double scaleY = ceiling > 0 ? (size.height - 8) / ceiling : 1.0;

    // 1. Draw linear ideal budget guide line if budget is set
    if (maxBudget > 0) {
      final guidePaint = Paint()
        ..color = guideColor.withValues(alpha: 0.30)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;

      final guidePath = Path();
      guidePath.moveTo(0, size.height - 4);
      final budgetY = (size.height - 4) - (maxBudget * scaleY);
      guidePath.lineTo(size.width, budgetY.clamp(4.0, size.height - 4));
      
      _drawDashedLine(canvas, guidePath, guidePaint);
    }

    // 2. Build cumulative spend path
    final path = Path();
    final fillPath = Path();

    final points = <Offset>[];
    for (int i = 0; i < cumulativeSpend.length; i++) {
      final x = totalDays > 1 ? (i * (size.width / (totalDays - 1))).clamp(0.0, size.width) : 0.0;
      final y = ((size.height - 4) - (cumulativeSpend[i] * scaleY)).clamp(4.0, size.height - 4);
      points.add(Offset(x, y));
    }

    if (points.isNotEmpty) {
      path.moveTo(points.first.dx, points.first.dy);
      fillPath.moveTo(points.first.dx, size.height);
      fillPath.lineTo(points.first.dx, points.first.dy);

      for (int i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
        fillPath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      fillPath.lineTo(points.last.dx, size.height);
      fillPath.close();

      // Draw gradient fill
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            primaryColor.withValues(alpha: 0.25),
            primaryColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

      canvas.drawPath(fillPath, fillPaint);

      // Draw smooth line stroke
      final linePaint = Paint()
        ..color = primaryColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(path, linePaint);

      // 3. Draw active head point
      final head = points.last;
      final headGlow = Paint()
        ..color = primaryColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(head, 6.0, headGlow);

      final headDot = Paint()
        ..color = primaryColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(head, 3.0, headDot);

      // 4. Draw scrub crosshair if user is currently scrubbing
      if (scrubbedDay != null && scrubbedDay! >= 1 && scrubbedDay! <= points.length) {
        final targetPt = points[scrubbedDay! - 1];

        // Vertical guide line
        final crosshairPaint = Paint()
          ..color = accentColor.withValues(alpha: 0.6)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke;
        canvas.drawLine(Offset(targetPt.dx, 0), Offset(targetPt.dx, size.height), crosshairPaint);

        // Scrub dot
        final scrubGlow = Paint()
          ..color = accentColor.withValues(alpha: 0.4)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(targetPt, 8.0, scrubGlow);

        final scrubDot = Paint()
          ..color = accentColor
          ..style = PaintingStyle.fill;
        canvas.drawCircle(targetPt, 4.0, scrubDot);
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Path path, Paint paint) {
    const dashWidth = 4.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final len = (distance + dashWidth < metric.length) ? dashWidth : metric.length - distance;
        final extract = metric.extractPath(distance, distance + len);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpendVelocityPainter oldDelegate) {
    return oldDelegate.cumulativeSpend != cumulativeSpend ||
        oldDelegate.scrubbedDay != scrubbedDay ||
        oldDelegate.maxBudget != maxBudget ||
        oldDelegate.currentDay != currentDay;
  }
}

// =============================================================================
// Category chip (horizontal scroll card)
// =============================================================================

class _CategoryChip extends ConsumerWidget {
  final String categoryId;
  final double amount;

  const _CategoryChip({required this.categoryId, required this.amount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryProvider); // trigger rebuild on category update
    final cat = ref.watch(categoryProvider.notifier).byId(categoryId);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    final budgetsAsync = ref.watch(homeBudgetsProvider);
    final budgets = budgetsAsync.valueOrNull ?? const [];
    final categoryBudget = budgets.cast<Budget?>().firstWhere(
      (b) => b?.categoryId == categoryId,
      orElse: () => null,
    );

    final hasBudget = categoryBudget != null && categoryBudget.amount > 0;
    final budgetAmount = hasBudget ? categoryBudget.amount : 0.0;
    final ratio = hasBudget ? (amount / budgetAmount).clamp(0.0, 1.0) : 0.0;
    final isOver = hasBudget && amount > budgetAmount;
    final percent = hasBudget ? ((amount / budgetAmount) * 100).toInt() : 0;

    final progressColor = isOver
        ? context.appColors.error
        : ratio >= 0.85
            ? const Color(0xFFF59E0B)
            : cat.color;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: () {
          final expenses = ref.read(monthlyExpensesProvider).valueOrNull ?? [];
          final selectedMonth = ref.read(currentMonthProvider);
          CategoryDrilldownSheet.show(
            context: context,
            categoryId: categoryId,
            allMonthExpenses: expenses,
            selectedMonth: selectedMonth,
          );
        },
        child: Container(
          width: 152,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainer,
            borderRadius: AppRadius.card,
            border: Border.all(
              color: isOver
                  ? context.appColors.error.withValues(alpha: 0.4)
                  : context.appColors.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cat.color.withValues(alpha: 0.12),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 20),
                  ),
                  if (hasBudget)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: progressColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isOver ? 'OVER' : '$percent%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: progressColor,
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                cat.name,
                style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatCurrency(amount, currencyCode, isMasked: isMasked),
                  style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                ),
              ),
              if (hasBudget) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    color: progressColor,
                    backgroundColor: context.appColors.surfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '/ ${formatCurrency(budgetAmount, currencyCode, isMasked: isMasked)}',
                  style: AppTextStyles.labelCaps(
                    color: isOver ? context.appColors.error : context.appColors.outline,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else ...[
                const SizedBox(height: 4),
                Text(
                  'No cap set',
                  style: AppTextStyles.labelCaps(
                    color: context.appColors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Date group header
// =============================================================================

class _DateHeader extends StatelessWidget {
  final String label;
  const _DateHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 2,
      ),
      color: context.appColors.surfaceContainerLowest.withValues(alpha: 0.50),
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
      ),
    );
  }
}

// =============================================================================
// Transaction tile
// =============================================================================

class _TransactionTile extends ConsumerWidget {
  final Expense expense;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _TransactionTile({required this.expense, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryProvider); // trigger rebuild on category update
    final cat = ref.watch(categoryProvider.notifier).byId(expense.categoryId);
    final currencyCode = ref.watch(currencyProvider);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: cat.color.withValues(alpha: 0.12),
                borderRadius: AppRadius.smAll,
              ),
              child: Icon(cat.icon, color: cat.color, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cat.name,
                    style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                  ),
                  if (expense.note != null && expense.note!.isNotEmpty)
                    Text(
                      expense.note!,
                      style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              formatCurrency(expense.amount, currencyCode, isMasked: ref.watch(privacyModeProvider)),
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Empty state
// =============================================================================

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.stackGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: context.appColors.primaryContainer.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.receipt_long_outlined,
                color: context.appColors.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No expenses yet',
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tap + to record your first expense.',
              style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.stackGap),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Expense'),
            ),
          ],
        ),
      ),
    );
  }
}

void _showHomeLayoutSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.appColors.surfaceContainerLow,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const _HomeLayoutSheet(),
  );
}

class _HomeLayoutSheet extends ConsumerWidget {
  const _HomeLayoutSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(homeLayoutProvider);
    final colors = context.appColors;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: AppRadius.pill,
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customize Home',
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                    ),
                    Text(
                      'Reorder or hide dashboard widgets',
                      style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {
                    AppHaptics.selectionClick();
                    ref.read(homeLayoutProvider.notifier).resetDefault();
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: layout.sections.length,
                onReorder: (oldIndex, newIndex) {
                  AppHaptics.selectionClick();
                  ref
                      .read(homeLayoutProvider.notifier)
                      .reorder(oldIndex, newIndex);
                },
                itemBuilder: (ctx, i) {
                  final sec = layout.sections[i];
                  return Container(
                    key: ValueKey(sec.id),
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 2,
                      ),
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      title: Text(
                        sec.id.title,
                        style: AppTextStyles.bodyMd(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        sec.id.subtitle,
                        style: AppTextStyles.bodyXs(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Switch.adaptive(
                        value: sec.enabled,
                        onChanged: (v) {
                          AppHaptics.selectionClick();
                          ref
                              .read(homeLayoutProvider.notifier)
                              .toggleSection(sec.id, v);
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

