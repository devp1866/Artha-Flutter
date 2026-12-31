import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_motion.dart';

/// Sparse fade + slight upward settle for hero cards and empty states.
///
/// Use sparingly on first-paint sections (never on long paginated lists).
/// Skips all animation and delay when reduced motion is enabled.
class StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration duration;
  final double offsetY;

  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = AppMotion.medium,
    this.offsetY = 10.0,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance> {
  Timer? _timer;
  bool _visible = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (AppMotion.reduced(context)) {
      _visible = true;
      return;
    }

    final delayMs = (widget.index * 35).clamp(0, 210);
    if (delayMs == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    } else {
      _timer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return widget.child;

    final duration = AppMotion.of(context, widget.duration);
    final curve = AppMotion.curveOf(context, AppMotion.standard);
    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: duration,
      curve: curve,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100),
        duration: duration,
        curve: curve,
        child: widget.child,
      ),
    );
  }
}
