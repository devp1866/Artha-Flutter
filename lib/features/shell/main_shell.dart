import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/app_haptics.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/router/app_router.dart';
import '../../core/services/offline_sync_service.dart';
import '../categories/providers/category_provider.dart';
import '../expenses/providers/expense_provider.dart';
import '../history/providers/history_paginated_provider.dart';
import '../ledger/providers/ledger_provider.dart';
import '../tags/providers/tag_provider.dart';

class MainShell extends ConsumerStatefulWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _speedDialController;
  late final Animation<double> _speedDialAnimation;
  bool _isSpeedDialOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _speedDialController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _speedDialAnimation = CurvedAnimation(
      parent: _speedDialController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
    });
  }

  @override
  void dispose() {
    _speedDialController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
    }
  }

  void _openSpeedDial() {
    AppHaptics.mediumImpact();
    setState(() => _isSpeedDialOpen = true);
    _speedDialController.forward();
  }

  void _closeSpeedDial() {
    AppHaptics.lightImpact();
    _speedDialController.reverse().then((_) {
      if (mounted) setState(() => _isSpeedDialOpen = false);
    });
  }

  static const _tabs = [
    _TabItem(
      route: AppRoutes.home,
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    _TabItem(
      route: AppRoutes.analytics,
      label: 'Insights',
      icon: Icons.query_stats_outlined,
      activeIcon: Icons.query_stats_rounded,
    ),
    _TabItem(
      route: AppRoutes.history,
      label: 'History',
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
    ),
    _TabItem(
      route: AppRoutes.settings,
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith(AppRoutes.analytics)) return 1;
    if (location.startsWith(AppRoutes.history)) return 2;
    if (location.startsWith(AppRoutes.settings)) return 3;
    return 0;
  }

  void _onTabTapped(int index) {
    if (_isSpeedDialOpen) _closeSpeedDial();
    AppHaptics.lightImpact();
    context.go(_tabs[index].route);
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _calculateSelectedIndex(context);

    ref.listen<SyncState>(offlineSyncServiceProvider, (prev, next) {
      if (prev?.isSyncing == true && !next.isSyncing && next.pendingCount == 0) {
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(allExpensesProvider);
        ref.invalidate(historyPaginatedProvider);
        ref.invalidate(ledgerPeopleProvider);
        ref.invalidate(categoryProvider);
        ref.invalidate(tagsProvider);
      }
    });

    return PopScope(
      canPop: !_isSpeedDialOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSpeedDialOpen) {
          _closeSpeedDial();
        }
      },
      child: Stack(
        children: [
          Scaffold(
            body: widget.child,
            extendBody: true, // content flows behind the bottom nav
            bottomNavigationBar: _LuminousBottomNav(
              currentIndex: currentIndex,
              tabs: _tabs,
              onTap: _onTabTapped,
            ),
            floatingActionButton: SizedBox(
              width: 56,
              height: 56,
              child: Material(
                color: context.appColors.primaryContainer,
                shape: const CircleBorder(),
                elevation: 6,
                shadowColor:
                    context.appColors.primaryContainer.withValues(alpha: 0.45),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    if (_isSpeedDialOpen) {
                      _closeSpeedDial();
                    } else {
                      AppHaptics.lightImpact();
                      context.push(AppRoutes.addExpense);
                    }
                  },
                  onLongPress: () {
                    if (!_isSpeedDialOpen) {
                      _openSpeedDial();
                    } else {
                      _closeSpeedDial();
                    }
                  },
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _speedDialAnimation,
                      builder: (context, child) {
                        return Transform.rotate(
                          angle: _speedDialAnimation.value * (math.pi / 4),
                          child: Icon(
                            Icons.add_rounded,
                            size: 32,
                            color: context.appColors.onPrimaryContainer,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          ),
          if (_isSpeedDialOpen) ...[
            // Dismiss scrim overlay
            Positioned.fill(
              child: FadeTransition(
                opacity: _speedDialAnimation,
                child: GestureDetector(
                  onTap: _closeSpeedDial,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
            // Speed dial actions list positioned directly above the FAB
            Positioned(
              right: 16,
              bottom: 92,
              child: _SpeedDialMenu(
                animation: _speedDialAnimation,
                onSelect: (route) {
                  _closeSpeedDial();
                  context.push(route);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// Speed Dial Actions Menu
// =============================================================================

class _SpeedDialItem {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String route;

  const _SpeedDialItem({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.route,
  });
}

class _SpeedDialMenu extends StatelessWidget {
  final Animation<double> animation;
  final ValueChanged<String> onSelect;

  const _SpeedDialMenu({
    required this.animation,
    required this.onSelect,
  });

  static const List<_SpeedDialItem> _items = [
    _SpeedDialItem(
      label: 'Log Expense',
      subtitle: 'Open instant numpad',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFF6366F1), // Primary Indigo
      route: AppRoutes.addExpense,
    ),
    _SpeedDialItem(
      label: 'Personal Ledger',
      subtitle: 'Track money owed / lent',
      icon: Icons.people_alt_rounded,
      color: Color(0xFF10B981), // Emerald
      route: AppRoutes.ledgerAddEntry,
    ),
    _SpeedDialItem(
      label: 'Recurring Bill',
      subtitle: 'Add periodic subscription',
      icon: Icons.autorenew_rounded,
      color: Color(0xFF06B6D4), // Cyan
      route: AppRoutes.addRecurringExpense,
    ),
    _SpeedDialItem(
      label: 'Catch-Up Days',
      subtitle: 'Fill unlogged past dates',
      icon: Icons.history_toggle_off_rounded,
      color: Color(0xFFF59E0B), // Amber
      route: AppRoutes.catchUp,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Helper chip
            Opacity(
              opacity: animation.value,
              child: Container(
                margin: const EdgeInsets.only(bottom: 10, right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerHigh
                      .withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: Text(
                  'Quick Actions',
                  style: AppTextStyles.bodyXs(
                          color: context.appColors.onSurfaceVariant)
                      .copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.5),
                ),
              ),
            ),
            for (int i = 0; i < _items.length; i++) ...[
              _buildItemRow(context, _items[i], i),
              if (i < _items.length - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  Widget _buildItemRow(BuildContext context, _SpeedDialItem item, int index) {
    final staggerDelay = (index * 0.12).clamp(0.0, 0.5);
    final itemProgress =
        ((animation.value - staggerDelay) / (1.0 - staggerDelay)).clamp(0.0, 1.0);
    final curvedProgress = Curves.easeOutCubic.transform(itemProgress);

    return Transform.translate(
      offset: Offset((1.0 - curvedProgress) * 28, (1.0 - curvedProgress) * 14),
      child: Opacity(
        opacity: itemProgress,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              AppHaptics.selectionClick();
              onSelect(item.route);
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.appColors.cardBorder,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.label,
                        style: AppTextStyles.bodyMd(
                                color: context.appColors.onSurface)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        item.subtitle,
                        style: AppTextStyles.bodyXs(
                            color: context.appColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: item.color.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      item.icon,
                      size: 20,
                      color: item.color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Luminous Bottom Navigation Bar
// Glassmorphism: surfaceContainerLow/80 + blur(12) + indigo top shadow.
// Active tab: primary-container stadium indicator.
// Inactive: outline-colored icon.
// =============================================================================
class _LuminousBottomNav extends StatelessWidget {
  final int currentIndex;
  final List<_TabItem> tabs;
  final ValueChanged<int> onTap;

  const _LuminousBottomNav({
    required this.currentIndex,
    required this.tabs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainerLow.withValues(alpha: 0.80),
            borderRadius: BorderRadius.only(
              topLeft: AppRadius.lg,
              topRight: AppRadius.lg,
            ),
            boxShadow: AppTheme.bottomNavShadow,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(tabs.length, (index) {
                  final tab = tabs[index];
                  final isSelected = index == currentIndex;
                  return _NavItem(
                    tab: tab,
                    isSelected: isSelected,
                    onTap: () => onTap(index),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final _TabItem tab;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: EdgeInsets.symmetric(
          horizontal: isSelected ? AppSpacing.md : AppSpacing.sm,
          vertical: AppSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? context.appColors.primaryContainer
              : Colors.transparent,
          borderRadius: AppRadius.pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? tab.activeIcon : tab.icon,
              color: isSelected
                  ? context.appColors.onPrimaryContainer
                  : context.appColors.outline,
              size: 22,
            ),
            if (isSelected) ...[
              const SizedBox(width: AppSpacing.xs),
              Text(
                tab.label.toUpperCase(),
                style: AppTextStyles.labelCaps(
                  color: context.appColors.onPrimaryContainer,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabItem {
  final String route;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _TabItem({
    required this.route,
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}
