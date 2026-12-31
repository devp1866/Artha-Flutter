import 'package:flutter/material.dart';
import '../../theme/app_motion.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/money.dart';

/// Smoothly interpolates displayed currency figures using tabular numerals.
///
/// Presentation only: accepts integer [Money] minor units for display and
/// exposes the **final** formatted value to screen readers via [Semantics] so
/// TalkBack/VoiceOver never announces flickering intermediate frames.
class AnimatedMoneyText extends StatelessWidget {
  final Money amount;
  final String currencyCode;
  final TextStyle style;
  final bool isMasked;
  final String prefix;
  final Duration duration;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  const AnimatedMoneyText({
    super.key,
    required this.amount,
    required this.currencyCode,
    required this.style,
    this.isMasked = false,
    this.prefix = '',
    this.duration = AppMotion.counter,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final tabularStyle = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final finalFormatted =
        '$prefix${formatCurrency(amount, currencyCode, isMasked: isMasked)}';
    final reduced = AppMotion.reduced(context);

    if (isMasked || reduced) {
      return Semantics(
        label: finalFormatted,
        excludeSemantics: true,
        child: Text(
          finalFormatted,
          style: tabularStyle,
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
        ),
      );
    }

    return Semantics(
      label: finalFormatted,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: amount.minorUnits.toDouble()),
        duration: AppMotion.of(context, duration),
        curve: AppMotion.curveOf(context, AppMotion.standard),
        builder: (context, value, _) {
          final current = Money.fromMinorUnits(value.round());
          return Text(
            '$prefix${formatCurrency(current, currencyCode)}',
            style: tabularStyle,
            maxLines: maxLines,
            overflow: overflow,
            textAlign: textAlign,
          );
        },
      ),
    );
  }
}
