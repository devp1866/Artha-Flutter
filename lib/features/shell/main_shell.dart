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

class _MainShellState extends ConsumerState<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
    }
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

    return Scaffold(
      body: widget.child,
      extendBody: true, // content flows behind the bottom nav
      bottomNavigationBar: _LuminousBottomNav(
        currentIndex: currentIndex,
        tabs: _tabs,
        onTap: _onTabTapped,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          AppHaptics.mediumImpact();
          context.push(AppRoutes.addExpense);
        },
        backgroundColor: context.appColors.primaryContainer,
        foregroundColor: context.appColors.onPrimaryContainer,
        elevation: 4,
        shape: const CircleBorder(),
        child: const Icon(Icons.add_rounded, size: 32),
      ),
      // Use endFloat with a bit of padding to avoid overlapping the navbar
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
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
          color: isSelected ? context.appColors.primaryContainer : Colors.transparent,
          borderRadius: AppRadius.pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? tab.activeIcon : tab.icon,
              color: isSelected ? context.appColors.onPrimaryContainer : context.appColors.outline,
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
