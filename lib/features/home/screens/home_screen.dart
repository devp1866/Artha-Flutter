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
import '../../expenses/widgets/quick_preset_strip.dart';

import '../../ledger/providers/ledger_provider.dart';
import '../../../core/categories/app_categories.dart';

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

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          'Artha',
          style: AppTextStyles.titleMd(color: context.appColors.primary)
              .copyWith(fontWeight: FontWeight.w800, letterSpacing: 0.5),
        ),
        actions: [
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
          // ── Hero: Total Spent ──────────────────────────────────────────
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
                      final overallBudget = budgets.where((b) => b.categoryId == null).fold(0.0, (s, b) => s + b.amount);
                      return _RotatingStatCard(total: total, expenses: expenses, budget: overallBudget, currencyCode: currencyCode);
                    },
                    loading: () => const ShimmerBox.card(height: 110),
                    error: (_, __) => _RotatingStatCard(total: total, expenses: expenses, budget: 0, currencyCode: currencyCode),
                  );
                },
              ),
            ),
          ),

          // ── Due Recurring Bills & Subscriptions Alert ──────────────────
          const SliverToBoxAdapter(
            child: DueBillsBanner(),
          ),

          // ── Missed Days Catch-Up Alert ─────────────────────────────────
          const SliverToBoxAdapter(
            child: MissedDaysBanner(),
          ),

          // ── Category chips ─────────────────────────────────────────────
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
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                        itemCount: topCategories.length > 10 ? 10 : topCategories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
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

          // ── Frequent & Quick Presets Strip ─────────────────────────────
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
              child: QuickPresetStrip(allowQuickLog: true),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),

          // ── Recent Activity header ─────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'RECENT ACTIVITY',
                    style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                  ),
                  TextButton(
                    onPressed: () {
                      context.go(AppRoutes.history);
                    },
                    child: Text(
                      'SEE ALL',
                      style: AppTextStyles.labelCaps(color: context.appColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Transaction list grouped by date ───────────────────────────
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
                      child: Icon(Icons.delete_outline, color: context.appColors.onError),
                    ),
                    confirmDismiss: (_) async {
                      AppHaptics.mediumImpact();
                      // Optimistically remove from paginated history
                      ref.read(historyPaginatedProvider.notifier).removeOptimistically(expense);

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
                            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                            action: SnackBarAction(
                              label: 'UNDO',
                              textColor: context.appColors.primary,
                              onPressed: () async {
                                AppHaptics.lightImpact();
                                try {
                                  await deleteFuture;
                                } catch (_) {}
                                await ref.read(expenseRepositoryProvider).insert(expense);
                                ref.read(historyPaginatedProvider.notifier).addOptimistically(expense);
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
                    ),
                  );
                },
                childCount: entry.value.length,
              ),
            ),
          ],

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
  const _RotatingStatCard({required this.total, required this.expenses, required this.budget, required this.currencyCode});

  @override
  ConsumerState<_RotatingStatCard> createState() => _RotatingStatCardState();
}

class _RotatingStatCardState extends ConsumerState<_RotatingStatCard> {
  final PageController _pageController = PageController();
  Timer? _timer;
  int _currentPage = 0;
  double _prevTotal = 0;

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
    _timer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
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
    // Restart timer when manually changed
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    
    final isMasked = ref.watch(privacyModeProvider);

    // Page 1: Total spent with smooth animated counter
    final totalSpentWidget = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'TOTAL SPENT',
          style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.xs),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: _prevTotal, end: widget.total),
          duration: const Duration(milliseconds: 650),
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
    final lastDayOfMonth = DateTime(now.year, now.month + 1, 0);
    final daysLeft = lastDayOfMonth.day - now.day;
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
      if (daysSince < 0) daysSince = 0; // In case of future dates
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

    return Column(
      children: [
        SizedBox(
          height: 90,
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
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(3, (index) {
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              height: 6,
              width: _currentPage == index ? 16 : 6,
              decoration: BoxDecoration(
                color: _currentPage == index
                    ? context.appColors.primary
                    : context.appColors.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        // Budget progress bar
        if (widget.budget > 0) ...[
          ClipRRect(
            borderRadius: AppRadius.pill,
            child: LinearProgressIndicator(
              value: (widget.total / widget.budget).clamp(0.0, 1.0),
              minHeight: 8,
              color: widget.total > widget.budget ? context.appColors.error : context.appColors.primaryContainer,
              backgroundColor: context.appColors.surfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatCurrency(0, widget.currencyCode, isMasked: isMasked), style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
              if (widget.total > widget.budget)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 14, color: context.appColors.error),
                    const SizedBox(width: 4),
                    Text(
                      'Over Budget by ${formatCurrency(widget.total - widget.budget, widget.currencyCode, isMasked: isMasked)}',
                      style: AppTextStyles.labelCaps(color: context.appColors.error),
                    ),
                  ],
                )
              else
                Text(
                  'Budget: ${formatCurrency(widget.budget, widget.currencyCode, isMasked: isMasked)}',
                  style: AppTextStyles.labelCaps(color: context.appColors.outline),
                ),
            ],
          ),
        ] else ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'No overall budget set for this month',
            style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
          ),
        ],
      ],
    );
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

    return Container(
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

  const _TransactionTile({required this.expense, this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryProvider); // trigger rebuild on category update
    final cat = ref.watch(categoryProvider.notifier).byId(expense.categoryId);
    final currencyCode = ref.watch(currencyProvider);

    return InkWell(
      onTap: onTap,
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

