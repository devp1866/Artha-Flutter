import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/animated_money_text.dart';
import '../../../core/widgets/motion/press_scale.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/motion/staggered_entrance.dart';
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
import '../../../core/services/widget_sync_helper.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/widgets/offline_sync_badge.dart';
import '../widgets/due_bills_banner.dart';
import '../widgets/missed_days_banner.dart';
import '../providers/home_layout_provider.dart';
import '../../expenses/widgets/quick_preset_strip.dart';
import '../../history/screens/widgets/transaction_action_sheet.dart';
import '../../incomes/widgets/cash_flow_summary_card.dart';
import '../../insights/screens/widgets/category_drilldown_sheet.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../../core/providers/user_provider.dart';

part 'home_screen_content.dart';
part 'home_screen_stat_card.dart';
part 'home_screen_sparkline.dart';
part 'home_screen_widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(monthlyExpensesProvider);

    ref.listen(monthlyExpensesProvider, (_, next) {
      if (next.hasValue) unawaited(refreshWidgetsFromRepo(ref));
    });
    ref.listen(homeBudgetsProvider, (_, next) {
      if (next.hasValue) unawaited(refreshWidgetsFromRepo(ref));
    });
    ref.listen(ledgerPeopleProvider, (_, next) {
      if (next.hasValue) unawaited(refreshWidgetsFromRepo(ref));
    });
    ref.listen(currencyProvider, (_, __) {
      unawaited(refreshWidgetsFromRepo(ref));
    });

    final now = DateTime.now();
    final hour = now.hour;
    String greeting;
    IconData timeIcon;
    List<Color> moodColors;

    if (hour >= 5 && hour < 12) {
      greeting = 'Good morning';
      timeIcon = Icons.wb_twilight_rounded;
      moodColors = const [Color(0xFFF59E0B), Color(0xFFFB7185)];
    } else if (hour >= 12 && hour < 17) {
      greeting = 'Good afternoon';
      timeIcon = Icons.wb_sunny_rounded;
      moodColors = const [Color(0xFF06B6D4), Color(0xFF10B981)];
    } else if (hour >= 17 && hour < 21) {
      greeting = 'Good evening';
      timeIcon = Icons.wb_twilight_rounded;
      moodColors = const [Color(0xFF8B5CF6), Color(0xFFEC4899)];
    } else {
      greeting = 'Good night';
      timeIcon = Icons.nights_stay_rounded;
      moodColors = const [Color(0xFF6366F1), Color(0xFF38BDF8)];
    }

    final email = ref.watch(userEmailProvider);
    final storedName = ref.watch(displayNameProvider);
    final resolvedName = resolveGreetingName(userName: storedName, email: email);
    final displayName = resolvedName != null ? ', $resolvedName' : '';

    final expenses = expensesAsync.valueOrNull ?? [];
    final todayExpenses = expenses
        .where(
          (e) =>
              e.date.year == now.year &&
              e.date.month == now.month &&
              e.date.day == now.day,
        )
        .toList();
    final todayCount = todayExpenses.length;
    final todayTotal = Money.sum(todayExpenses.map((e) => e.amount));
    final currencyCode = ref.watch(currencyProvider);
    final isPrivacy = ref.watch(privacyModeProvider);

    final todaySubtitle = isPrivacy
        ? (todayCount == 0
            ? 'No expenses yet today'
            : '$todayCount ${todayCount == 1 ? 'expense' : 'expenses'} today')
        : (todayCount == 0
            ? 'No expenses yet today'
            : '$todayCount ${todayCount == 1 ? 'expense' : 'expenses'} • ${formatCurrency(todayTotal, currencyCode)}');

    return _HomeStartupEffects(
      child: Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: AppSpacing.md,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    '$greeting$displayName',
                    style: AppTextStyles.titleMd(
                      color: context.appColors.onSurface,
                    ).copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  timeIcon,
                  size: 18,
                  color: moodColors[0],
                ),
              ],
            ),
            const SizedBox(height: 1),
            Text(
              todaySubtitle,
              style: AppTextStyles.bodyXs(
                color: context.appColors.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
            child: SmoothStateSwitcher(
              alignment: Alignment.topCenter,
              child: expensesAsync.when(
                loading: () => const HomeShimmer(key: ValueKey('home_loading')),
                error: (e, _) => AppErrorView(
                  key: const ValueKey('home_error'),
                  message: 'Unable to load expenses.',
                  onRetry: () => ref.invalidate(monthlyExpensesProvider),
                ),
                data: (expenses) => expenses.isEmpty
                    ? _EmptyState(
                        key: const ValueKey('home_empty'),
                        onAdd: () => context.push(AppRoutes.addExpense),
                      )
                    : _HomeContent(
                        key: const ValueKey('home_data'),
                        expenses: expenses,
                        onAdd: () => context.push(AppRoutes.addExpense),
                      ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class _HomeStartupEffects extends ConsumerStatefulWidget {
  final Widget child;
  const _HomeStartupEffects({required this.child});

  @override
  ConsumerState<_HomeStartupEffects> createState() =>
      _HomeStartupEffectsState();
}

class _HomeStartupEffectsState extends ConsumerState<_HomeStartupEffects> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NotificationService().requestPermissionIfNeeded(context);
      unawaited(refreshWidgetsFromRepo(ref));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _MonthPill extends ConsumerWidget {
  const _MonthPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(currentMonthProvider);
    final label = DateFormat('MMMM yyyy').format(month);
    final canGoNext =
        DateTime(month.year, month.month + 1).isBefore(DateTime.now());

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
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.bodyLg(
                        color: context.appColors.onSurface,
                      ),
                    ),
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
