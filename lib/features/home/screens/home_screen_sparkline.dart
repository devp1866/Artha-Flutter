part of 'home_screen.dart';

class _SpendVelocitySparkline extends StatelessWidget {
  final List<double> cumulativeSpend;
  final double maxBudget;
  final int totalDays;
  final int currentDay;
  final int? scrubbedDay;
  final ValueChanged<int>? onScrub;
  final VoidCallback? onScrubEnd;
  final Color primaryColor;
  final Color guideColor;
  final Color accentColor;

  const _SpendVelocitySparkline({
    required this.cumulativeSpend,
    required this.maxBudget,
    required this.totalDays,
    required this.currentDay,
    this.scrubbedDay,
    this.onScrub,
    this.onScrubEnd,
    required this.primaryColor,
    required this.guideColor,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) =>
              _handleTouch(details.localPosition.dx, width),
          onHorizontalDragUpdate: (details) =>
              _handleTouch(details.localPosition.dx, width),
          onHorizontalDragEnd: (_) => onScrubEnd?.call(),
          onHorizontalDragCancel: () => onScrubEnd?.call(),
          onTapDown: (details) => _handleTouch(details.localPosition.dx, width),
          onTapUp: (_) => onScrubEnd?.call(),
          onTapCancel: () => onScrubEnd?.call(),
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: CustomPaint(
              painter: _SpendVelocityPainter(
                cumulativeSpend: cumulativeSpend,
                maxBudget: maxBudget,
                totalDays: totalDays,
                currentDay: currentDay,
                scrubbedDay: scrubbedDay,
                primaryColor: primaryColor,
                guideColor: guideColor,
                accentColor: accentColor,
              ),
            ),
          ),
        );
      },
    );
  }

  void _handleTouch(double localX, double totalWidth) {
    if (totalWidth <= 0 || currentDay <= 0) return;
    final ratio = (localX / totalWidth).clamp(0.0, 1.0);
    final day = (ratio * currentDay).ceil().clamp(1, currentDay);
    onScrub?.call(day);
  }
}

class _SpendVelocityPainter extends CustomPainter {
  final List<double> cumulativeSpend;
  final double maxBudget;
  final int totalDays;
  final int currentDay;
  final int? scrubbedDay;
  final Color primaryColor;
  final Color guideColor;
  final Color accentColor;

  _SpendVelocityPainter({
    required this.cumulativeSpend,
    required this.maxBudget,
    required this.totalDays,
    required this.currentDay,
    this.scrubbedDay,
    required this.primaryColor,
    required this.guideColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || cumulativeSpend.isEmpty) return;

    final double highestSpend =
        cumulativeSpend.isNotEmpty ? cumulativeSpend.last : 0.0;
    final double ceiling = maxBudget > highestSpend ? maxBudget : highestSpend;
    final double scaleY = ceiling > 0 ? (size.height - 8) / ceiling : 1.0;

    if (maxBudget > 0) {
      final guidePaint = Paint()
        ..color = guideColor.withValues(alpha: 0.30)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;

      final guidePath = Path()
        ..moveTo(0, size.height - 4)
        ..lineTo(
          size.width,
          ((size.height - 4) - (maxBudget * scaleY)).clamp(4.0, size.height - 4),
        );

      _drawDashedLine(canvas, guidePath, guidePaint);
    }

    final path = Path();
    final fillPath = Path();

    final points = <Offset>[];
    for (int i = 0; i < cumulativeSpend.length; i++) {
      final x = totalDays > 1
          ? (i * (size.width / (totalDays - 1))).clamp(0.0, size.width)
          : 0.0;
      final y = ((size.height - 4) - (cumulativeSpend[i] * scaleY))
          .clamp(4.0, size.height - 4);
      points.add(Offset(x, y));
    }

    if (points.isNotEmpty) {
      path.moveTo(points.first.dx, points.first.dy);
      fillPath.moveTo(points.first.dx, size.height);
      fillPath.lineTo(points.first.dx, points.first.dy);

      for (int i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
        fillPath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      fillPath.lineTo(points.last.dx, size.height);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            primaryColor.withValues(alpha: 0.25),
            primaryColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

      canvas.drawPath(fillPath, fillPaint);

      final linePaint = Paint()
        ..color = primaryColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(path, linePaint);

      final head = points.last;
      final headGlow = Paint()
        ..color = primaryColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(head, 6.0, headGlow);

      final headDot = Paint()
        ..color = primaryColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(head, 3.0, headDot);

      if (scrubbedDay != null &&
          scrubbedDay! >= 1 &&
          scrubbedDay! <= points.length) {
        final targetPt = points[scrubbedDay! - 1];

        final crosshairPaint = Paint()
          ..color = accentColor.withValues(alpha: 0.6)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(targetPt.dx, 0),
          Offset(targetPt.dx, size.height),
          crosshairPaint,
        );

        final scrubGlow = Paint()
          ..color = accentColor.withValues(alpha: 0.4)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(targetPt, 8.0, scrubGlow);

        final scrubDot = Paint()
          ..color = accentColor
          ..style = PaintingStyle.fill;
        canvas.drawCircle(targetPt, 4.0, scrubDot);
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Path path, Paint paint) {
    const dashWidth = 4.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final len = (distance + dashWidth < metric.length)
            ? dashWidth
            : metric.length - distance;
        final extract = metric.extractPath(distance, distance + len);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpendVelocityPainter oldDelegate) {
    return oldDelegate.cumulativeSpend != cumulativeSpend ||
        oldDelegate.scrubbedDay != scrubbedDay ||
        oldDelegate.maxBudget != maxBudget ||
        oldDelegate.currentDay != currentDay;
  }
}
