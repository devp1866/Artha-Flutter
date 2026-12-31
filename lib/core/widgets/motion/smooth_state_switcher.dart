import 'package:flutter/material.dart';
import '../../theme/app_motion.dart';

/// Crossfades (with optional tiny slide) between keyed states such as
/// loading → empty / error / data, honoring reduced-motion settings.
class SmoothStateSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final bool slide;
  final AlignmentGeometry alignment;

  const SmoothStateSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.medium,
    this.slide = false,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = AppMotion.of(context, duration);
    if (effectiveDuration == Duration.zero) {
      return child;
    }

    return AnimatedSwitcher(
      duration: effectiveDuration,
      reverseDuration: Duration(
        milliseconds: (effectiveDuration.inMilliseconds * 0.75).round(),
      ),
      switchInCurve: AppMotion.curveOf(context, AppMotion.standard),
      switchOutCurve: AppMotion.curveOf(context, AppMotion.exit),
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: alignment,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        final fade = FadeTransition(opacity: animation, child: child);
        if (!slide) return fade;
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(animation),
          child: fade,
        );
      },
      child: child,
    );
  }
}
