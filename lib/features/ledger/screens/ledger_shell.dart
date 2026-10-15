import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/router/app_router.dart';
import 'people_screen.dart';
import 'reminders_screen.dart';

// ─────────────────────────────────────────────
// LedgerShell — own Scaffold with bottom nav + FAB
// Back always returns to /settings.
// ─────────────────────────────────────────────
class LedgerShell extends ConsumerStatefulWidget {
  final Widget child;
  const LedgerShell({super.key, required this.child});

  @override
  ConsumerState<LedgerShell> createState() => _LedgerShellState();
}

class _LedgerShellState extends ConsumerState<LedgerShell>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;

  late final AnimationController _navAnim;

  @override
  void initState() {
    super.initState();
    _navAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _navAnim.forward();
  }

  @override
  void dispose() {
    _navAnim.dispose();
    super.dispose();
  }

  static const _tabs = [
    _LedgerTab(
      label: 'People',
      icon: Icons.people_outline_rounded,
      activeIcon: Icons.people_rounded,
    ),
    _LedgerTab(
      label: 'Reminders',
      icon: Icons.alarm_outlined,
      activeIcon: Icons.alarm_rounded,
    ),
  ];

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    AppHaptics.selectionClick();
    _navAnim.forward(from: 0.0);
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return PopScope(
      // Back always pops to settings
      canPop: false,
      onPopInvokedWithResult: (_, __) => context.go(AppRoutes.settings),
      child: Scaffold(
        backgroundColor: colors.background,
        extendBody: true,
        appBar: AppBar(
          backgroundColor: colors.surfaceContainerLow,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back to Settings',
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                color: colors.onSurface, size: 20),
            onPressed: () => context.go(AppRoutes.settings),
          ),
          title: Row(
            children: [
              Icon(Icons.handshake_outlined,
                  color: colors.secondaryContainer, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Text('Personal Ledger',
                  style: AppTextStyles.titleMd(color: colors.onSurface)),
            ],
          ),
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(
            key: ValueKey(_currentIndex),
            child: _currentIndex == 0
                ? const PeopleScreen()
                : const RemindersScreen(),
          ),
        ),
        bottomNavigationBar: _LedgerBottomNav(
          currentIndex: _currentIndex,
          tabs: _tabs,
          onTap: _onTabTapped,
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () {
            AppHaptics.mediumImpact();
            context.push(AppRoutes.ledgerAddEntry);
          },
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          elevation: 4,
          icon: const Icon(Icons.add_rounded),
          label: Text('Add Entry',
              style: AppTextStyles.bodySm(color: colors.onPrimaryContainer)),
          shape:
              RoundedRectangleBorder(borderRadius: AppRadius.pill),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Glassmorphism bottom nav — same style as MainShell
// but uses secondaryContainer accent to visually
// distinguish this sub-app.
// ─────────────────────────────────────────────
class _LedgerBottomNav extends StatelessWidget {
  final int currentIndex;
  final List<_LedgerTab> tabs;
  final ValueChanged<int> onTap;

  const _LedgerBottomNav({
    required this.currentIndex,
    required this.tabs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow.withValues(alpha: 0.85),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
            border: Border(
              top: BorderSide(
                color: colors.secondaryContainer.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(tabs.length, (i) {
                  final tab = tabs[i];
                  final selected = i == currentIndex;
                  return GestureDetector(
                    onTap: () => onTap(i),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOut,
                      padding: EdgeInsets.symmetric(
                        horizontal:
                            selected ? AppSpacing.md : AppSpacing.sm,
                        vertical: AppSpacing.xs + 2,
                      ),
                      decoration: BoxDecoration(
                        // Use secondaryContainer (teal) for Ledger active state
                        color: selected
                            ? colors.secondaryContainer.withValues(alpha: 0.25)
                            : Colors.transparent,
                        borderRadius: AppRadius.pill,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            selected ? tab.activeIcon : tab.icon,
                            color: selected
                                ? colors.secondaryContainer
                                : colors.outline,
                            size: 22,
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Text(
                              tab.label.toUpperCase(),
                              style: AppTextStyles.labelCaps(
                                  color: colors.secondaryContainer),
                            ),
                          ],
                        ],
                      ),
                    ),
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

class _LedgerTab {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  const _LedgerTab(
      {required this.label, required this.icon, required this.activeIcon});
}
