import 'package:flutter/material.dart';
import '../../theme/app_motion.dart';

/// Adds subtle tactile press-down scaling without intercepting or delaying taps.
///
/// Uses a [Listener] so child [InkWell] / [GestureDetector] / button callbacks
/// fire immediately and retain their own splash, semantics, and hit testing.
class PressScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final Duration duration;
  final bool enabled;

  const PressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
    this.duration = const Duration(milliseconds: 120),
    this.enabled = true,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    if (!mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    if (!widget.enabled || reduced) return widget.child;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: AppMotion.of(context, widget.duration),
        curve: AppMotion.curveOf(context, AppMotion.standard),
        child: widget.child,
      ),
    );
  }
}
