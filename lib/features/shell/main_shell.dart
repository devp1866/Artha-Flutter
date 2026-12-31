import 'dart:async';
import 'dart:math' as math;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/app_haptics.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/user_provider.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/router/app_router.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/widgets/motion/press_scale.dart';
import '../categories/providers/category_provider.dart';
import '../expenses/providers/expense_provider.dart';
import '../history/providers/history_paginated_provider.dart';
import '../history/screens/history_screen.dart';
import '../home/screens/home_screen.dart';
import '../insights/screens/insights_screen.dart';
import '../ledger/providers/ledger_provider.dart';
import '../settings/screens/settings_screen.dart';
import '../tags/providers/tag_provider.dart';
import 'widgets/floating_glass_nav_bar.dart';

class MainShell extends ConsumerStatefulWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late final AnimationController _speedDialController;
  late final Animation<double> _speedDialAnimation;
  late final AnimationController _navBarHideController;
  late final Animation<double> _navBarHideAnimation;
  late final PageController _pageController;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _wasOffline = false;
  bool _isSpeedDialOpen = false;
  int? _pendingPageSync;
  String? _lastShownSyncError;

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
    _navBarHideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 0.0,
    );
    _navBarHideAnimation = CurvedAnimation(
      parent: _navBarHideController,
      curve: Curves.easeInOutCubic,
    );
    _pageController = PageController();

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      if (isOnline && _wasOffline) {
        unawaited(
          ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations(),
        );
      }
      _wasOffline = !isOnline;
    });

    unawaited(
      Connectivity().checkConnectivity().then((results) {
        if (mounted) {
          _wasOffline = !results.any((r) => r != ConnectivityResult.none);
        }
      }),
    );

    ref.listenManual<SyncState>(offlineSyncServiceProvider, (prev, next) {
      final err = next.lastError;
      if (err != null && err.isNotEmpty && err != _lastShownSyncError && mounted) {
        _lastShownSyncError = err;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(err)),
        );
      } else if (err == null) {
        _lastShownSyncError = null;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _pageController.dispose();
    _speedDialController.dispose();
    _navBarHideController.dispose();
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
    if (AppMotion.reduced(context)) {
      _speedDialController.value = 1.0;
    } else {
      _speedDialController.forward();
    }
  }

  void _closeSpeedDial() {
    AppHaptics.lightImpact();
    if (AppMotion.reduced(context)) {
      _speedDialController.value = 0.0;
      if (mounted) setState(() => _isSpeedDialOpen = false);
      return;
    }
    _speedDialController.reverse().then((_) {
      if (mounted) setState(() => _isSpeedDialOpen = false);
    });
  }

  static const List<String> _tabRoutes = [
    AppRoutes.home,
    AppRoutes.analytics,
    AppRoutes.history,
    AppRoutes.settings,
  ];

  List<FloatingNavTab> _buildTabs(BuildContext context, int currentIndex) {
    final colors = context.appColors;
    final storedName = ref.watch(displayNameProvider);
    final email = ref.watch(userEmailProvider);
    final initial = resolveAvatarInitial(userName: storedName, email: email);

    return [
      const FloatingNavTab(
        route: AppRoutes.home,
        label: 'Home',
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
      ),
      const FloatingNavTab(
        route: AppRoutes.analytics,
        label: 'Insights',
        icon: Icons.query_stats_outlined,
        activeIcon: Icons.query_stats_rounded,
      ),
      const FloatingNavTab(
        route: AppRoutes.history,
        label: 'History',
        icon: Icons.account_balance_wallet_outlined,
        activeIcon: Icons.account_balance_wallet_rounded,
      ),
      FloatingNavTab(
        route: AppRoutes.settings,
        label: 'Profile',
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        customIcon: _buildProfileAvatar(colors, initial, false),
        activeCustomIcon: _buildProfileAvatar(colors, initial, true),
      ),
    ];
  }

  Widget _buildProfileAvatar(
      AppColorsExtension colors, String initial, bool isSelected) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: isSelected
                ? [colors.primary, colors.primary.withValues(alpha: 0.80)]
                : [
                    colors.surfaceContainerHighest,
                    colors.surfaceContainerHigh,
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: isSelected ? colors.primary : colors.cardBorder,
            width: 1.5,
          ),
        ),
        child: Center(
          child: Text(
            initial,
            style: TextStyle(
              color: isSelected ? Colors.white : colors.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith(AppRoutes.analytics)) return 1;
    if (location.startsWith(AppRoutes.history)) return 2;
    if (location.startsWith(AppRoutes.settings)) return 3;
    return 0;
  }

  void _onTabTapped(int index) {
    if (_isSpeedDialOpen) _closeSpeedDial();
    if (_navBarHideController.value > 0.0) {
      if (AppMotion.reduced(context)) {
        _navBarHideController.value = 0.0;
      } else {
        _navBarHideController.reverse();
      }
    }
    if (_pageController.hasClients) {
      if (AppMotion.reduced(context)) {
        _pageController.jumpToPage(index);
      } else {
        _pageController.animateToPage(
          index,
          duration: AppMotion.of(context, const Duration(milliseconds: 280)),
          curve: AppMotion.curveOf(context, AppMotion.standard),
        );
      }
    }
    context.go(_tabRoutes[index]);
  }

  void _schedulePageSync(int targetIndex) {
    if (_pendingPageSync == targetIndex) return;
    _pendingPageSync = targetIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingPageSync = null;
      if (!mounted || !_pageController.hasClients) return;
      final currentPage = _pageController.page?.round();
      if (currentPage == targetIndex) return;
      if (AppMotion.reduced(context)) {
        _pageController.jumpToPage(targetIndex);
      } else {
        _pageController.animateToPage(
          targetIndex,
          duration: AppMotion.of(context, const Duration(milliseconds: 280)),
          curve: AppMotion.curveOf(context, AppMotion.standard),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _calculateSelectedIndex(context);
    final colors = context.appColors;

    // Keep page controller synchronized after frame if route changed externally.
    if (_pageController.hasClients &&
        _pageController.page?.round() != currentIndex) {
      _schedulePageSync(currentIndex);
    }

    ref.listen<SyncState>(offlineSyncServiceProvider, (prev, next) {
      if (prev?.isSyncing == true &&
          !next.isSyncing &&
          next.pendingCount == 0) {
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(allExpensesProvider);
        ref.invalidate(historyPaginatedProvider);
        ref.invalidate(ledgerPeopleProvider);
        ref.invalidate(categoryProvider);
        ref.invalidate(tagsProvider);
      }
    });

    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final navDockBottom = bottomPadding > 0 ? bottomPadding + 4 : 14.0;
    final fabBottom = navDockBottom + 66.0 + 12.0;
    final speedDialBottom = fabBottom + 56.0 + 12.0;

    return PopScope(
      canPop: !_isSpeedDialOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSpeedDialOpen) {
          _closeSpeedDial();
        }
      },
      child: Stack(
        children: [
          // ── Main Page Content with Fluid Horizontal Swiping ─────────────
          Scaffold(
            extendBody: true,
            body: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (_isSpeedDialOpen) return false;
                if (notification is UserScrollNotification &&
                    notification.metrics.axis == Axis.vertical) {
                  if (notification.direction == ScrollDirection.reverse) {
                    if (_navBarHideController.value == 0.0 &&
                        !_navBarHideController.isAnimating) {
                      if (AppMotion.reduced(context)) {
                        _navBarHideController.value = 1.0;
                      } else {
                        _navBarHideController.forward();
                      }
                    }
                  } else if (notification.direction == ScrollDirection.forward) {
                    if (_navBarHideController.value == 1.0 &&
                        !_navBarHideController.isAnimating) {
                      if (AppMotion.reduced(context)) {
                        _navBarHideController.value = 0.0;
                      } else {
                        _navBarHideController.reverse();
                      }
                    }
                  }
                } else if (notification is ScrollUpdateNotification &&
                    notification.metrics.axis == Axis.vertical) {
                  if (notification.metrics.pixels <= 10 &&
                      _navBarHideController.value > 0.0 &&
                      !_navBarHideController.isAnimating) {
                    if (AppMotion.reduced(context)) {
                      _navBarHideController.value = 0.0;
                    } else {
                      _navBarHideController.reverse();
                    }
                  }
                }
                return false;
              },
              child: PageView(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  if (_isSpeedDialOpen) _closeSpeedDial();
                  if (_navBarHideController.value > 0.0) {
                    _navBarHideController.reverse();
                  }
                  if (index != currentIndex) {
                    AppHaptics.selectionClick();
                    context.go(_tabRoutes[index]);
                  }
                },
                children: const [
                  HomeScreen(),
                  InsightsScreen(),
                  HistoryScreen(),
                  SettingsScreen(),
                ],
              ),
            ),
          ),

          // ── Floating Action Button (Right Edge, Above Nav Dock) ───────────
          AnimatedBuilder(
            animation: _navBarHideAnimation,
            builder: (context, _) {
              final hideProgress = _navBarHideAnimation.value;
              final translateY = hideProgress * (fabBottom + 85);
              final opacity = (1.0 - hideProgress).clamp(0.0, 1.0);
              return Positioned(
                right: 18,
                bottom: fabBottom,
                child: Transform.translate(
                  offset: Offset(0, translateY),
                  child: Opacity(
                    opacity: opacity,
                    child: IgnorePointer(
                      ignoring: hideProgress > 0.5,
                      child: PressScale(
                        pressedScale: 0.93,
                        child: Semantics(
                          label: 'Add expense',
                          button: true,
                          child: Tooltip(
                            message: 'Add expense (hold for quick actions)',
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: Material(
                                color: colors.primaryContainer,
                                shape: const CircleBorder(),
                                elevation: 6,
                                shadowColor: colors.primaryContainer
                                    .withValues(alpha: 0.45),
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
                                          angle: _speedDialAnimation.value *
                                              (math.pi / 4),
                                          child: Icon(
                                            Icons.add_rounded,
                                            size: 32,
                                            color: colors.onPrimaryContainer,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          // ── Floating Glass Nav Dock (Exact Telegram Android Style) ───────
          AnimatedBuilder(
            animation: _navBarHideAnimation,
            builder: (context, _) {
              final hideProgress = _navBarHideAnimation.value;
              final translateY = hideProgress * (navDockBottom + 85);
              final opacity = (1.0 - hideProgress).clamp(0.0, 1.0);
              return Positioned(
                left: 16,
                right: 16,
                bottom: navDockBottom,
                child: Transform.translate(
                  offset: Offset(0, translateY),
                  child: Opacity(
                    opacity: opacity,
                    child: IgnorePointer(
                      ignoring: hideProgress > 0.5,
                      child: FloatingGlassNavBar(
                        currentIndex: currentIndex,
                        tabs: _buildTabs(context, currentIndex),
                        onTap: _onTabTapped,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          // ── Speed Dial Backdrop Scrim Overlay ───────────────────────────
          if (_isSpeedDialOpen)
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

          // ── Speed Dial Actions Stack (Directly Above FAB) ────────────────
          if (_isSpeedDialOpen)
            Positioned(
              right: 18,
              bottom: speedDialBottom,
              child: _SpeedDialMenu(
                animation: _speedDialAnimation,
                onSelect: (route) {
                  _closeSpeedDial();
                  context.push(route);
                },
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Speed Dial Secondary Actions Menu (Pops upward above the FAB)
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
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                        .copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      decoration: TextDecoration.none,
                    ),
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
      ),
    );
  }

  Widget _buildItemRow(BuildContext context, _SpeedDialItem item, int index) {
    final reduced = AppMotion.reduced(context);
    final staggerDelay = (index * 0.12).clamp(0.0, 0.5);
    final itemProgress = reduced
        ? 1.0
        : ((animation.value - staggerDelay) / (1.0 - staggerDelay))
            .clamp(0.0, 1.0);
    final curvedProgress =
        reduced ? 1.0 : AppMotion.standard.transform(itemProgress);

    return Transform.translate(
      offset: Offset((1.0 - curvedProgress) * 28, (1.0 - curvedProgress) * 14),
      child: Opacity(
        opacity: itemProgress,
        child: PressScale(
          child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              AppHaptics.selectionClick();
              onSelect(item.route);
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                            .copyWith(
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      Text(
                        item.subtitle,
                        style: AppTextStyles.bodyXs(
                            color: context.appColors.onSurfaceVariant).copyWith(
                          decoration: TextDecoration.none,
                        ),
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
      ),
    );
  }
}
