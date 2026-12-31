import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/press_scale.dart';

class FloatingNavTab {
  final String route;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int? badgeCount;
  final Widget? customIcon;
  final Widget? activeCustomIcon;

  const FloatingNavTab({
    required this.route,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount,
    this.customIcon,
    this.activeCustomIcon,
  });
}

class FloatingGlassNavBar extends StatefulWidget {
  final int currentIndex;
  final List<FloatingNavTab> tabs;
  final ValueChanged<int> onTap;

  const FloatingGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.tabs,
    required this.onTap,
  });

  @override
  State<FloatingGlassNavBar> createState() => _FloatingGlassNavBarState();
}

class _FloatingGlassNavBarState extends State<FloatingGlassNavBar> {
  int? _draggedIndex;

  static const double _indicatorWidth = 56.0;
  static const double _indicatorHeight = 32.0;

  void _handleDrag(DragUpdateDetails details, double totalWidth) {
    if (totalWidth <= 0 || widget.tabs.isEmpty) return;
    final itemWidth = totalWidth / widget.tabs.length;
    final localX = details.localPosition.dx.clamp(0.0, totalWidth - 1);
    final targetIndex =
        (localX / itemWidth).floor().clamp(0, widget.tabs.length - 1);

    if (targetIndex != widget.currentIndex && targetIndex != _draggedIndex) {
      _draggedIndex = targetIndex;
      AppHaptics.selectionClick();
      widget.onTap(targetIndex);
    }
  }

  void _handleDragEnd(DragEndDetails details) {
    _draggedIndex = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Adapts seamlessly to Light, Dark, and OLED Pitch Black modes
    final isOled = colors.background.toARGB32() == 0xFF000000;
    final glassColor = isOled
        ? Colors.black.withValues(alpha: 0.85)
        : isDark
            ? colors.surfaceContainerLow.withValues(alpha: 0.82)
            : Colors.white.withValues(alpha: 0.82);

    final borderColor = isOled
        ? colors.primary.withValues(alpha: 0.35)
        : isDark
            ? colors.cardBorder.withValues(alpha: 0.70)
            : Colors.white.withValues(alpha: 0.65);

    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(33),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.40)
                    : const Color(0x18000000),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(33),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                decoration: BoxDecoration(
                  color: glassColor,
                  borderRadius: BorderRadius.circular(33),
                  border: Border.all(color: borderColor, width: 1.2),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final totalWidth = constraints.maxWidth;
                    final tabWidth = totalWidth / widget.tabs.length;
                    final indicatorLeft = (widget.currentIndex * tabWidth) +
                        (tabWidth - _indicatorWidth) / 2;

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) => _handleDrag(d, totalWidth),
                      onHorizontalDragEnd: _handleDragEnd,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          // Telegram-style sliding liquid active capsule around icon
                          AnimatedPositioned(
                            duration: AppMotion.of(context, AppMotion.medium),
                            curve: AppMotion.curveOf(context, AppMotion.standard),
                            left: indicatorLeft,
                            top: 8.0,
                            width: _indicatorWidth,
                            height: _indicatorHeight,
                            child: Container(
                              decoration: BoxDecoration(
                                color: colors.primary
                                    .withValues(alpha: isDark ? 0.22 : 0.16),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: colors.primary
                                      .withValues(alpha: isDark ? 0.35 : 0.25),
                                  width: 1.0,
                                ),
                              ),
                            ),
                          ),
                          // Tab items
                          Row(
                            children: List.generate(widget.tabs.length, (index) {
                              final tab = widget.tabs[index];
                              final isSelected = index == widget.currentIndex;

                              return Expanded(
                                child: _NavBarItem(
                                  tab: tab,
                                  isSelected: isSelected,
                                  onTap: () {
                                    if (!isSelected) {
                                      AppHaptics.selectionClick();
                                      widget.onTap(index);
                                    }
                                  },
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  final FloatingNavTab tab;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final iconColor = isSelected
        ? colors.primary
        : colors.onSurfaceVariant.withValues(alpha: 0.70);

    final textColor = isSelected
        ? colors.primary
        : colors.onSurfaceVariant.withValues(alpha: 0.70);

    return PressScale(
      pressedScale: 0.94,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon container with height 32, exactly centered within the active indicator
              SizedBox(
                height: 32,
                child: Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      AnimatedScale(
                        scale: isSelected ? 1.08 : 1.0,
                        duration: AppMotion.of(context, AppMotion.fast),
                        curve: AppMotion.curveOf(context, AppMotion.standard),
                        child: tab.customIcon != null
                            ? (isSelected && tab.activeCustomIcon != null
                                ? tab.activeCustomIcon!
                                : tab.customIcon!)
                            : Icon(
                                isSelected ? tab.activeIcon : tab.icon,
                                color: iconColor,
                                size: 24,
                              ),
                      ),
                      if (tab.badgeCount != null && tab.badgeCount! > 0)
                        Positioned(
                          top: -3,
                          right: -12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? Colors.black.withValues(alpha: 0.60)
                                    : Colors.white,
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              tab.badgeCount! > 99 ? '99+' : '${tab.badgeCount}',
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                height: 1.1,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: AppMotion.of(context, AppMotion.fast),
                curve: AppMotion.curveOf(context, AppMotion.standard),
                style: AppTextStyles.bodySm(color: textColor).copyWith(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0.1,
                  decoration: TextDecoration.none,
                ),
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
