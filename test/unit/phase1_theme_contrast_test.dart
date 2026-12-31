import 'dart:math' as math;

import 'package:artha/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) +
      0.7152 * channel(c.g) +
      0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void _assertPaletteWcagAa(String name, AppColorsExtension c) {
  final pairs = <(String, Color, Color)>[
    ('onPrimaryContainer / primaryContainer', c.onPrimaryContainer, c.primaryContainer),
    ('onSecondary / secondary', c.onSecondary, c.secondary),
    ('onSecondaryContainer / secondaryContainer', c.onSecondaryContainer, c.secondaryContainer),
    ('onTertiaryContainer / tertiaryContainer', c.onTertiaryContainer, c.tertiaryContainer),
    ('onError / error', c.onError, c.error),
    ('onErrorContainer / errorContainer', c.onErrorContainer, c.errorContainer),
    ('onSuccess / success', c.onSuccess, c.success),
    ('onWarning / warning', c.onWarning, c.warning),
    ('onSurface / background', c.onSurface, c.background),
    ('onSurfaceVariant / surfaceContainerLow', c.onSurfaceVariant, c.surfaceContainerLow),
  ];

  for (final (label, fg, bg) in pairs) {
    final ratio = _contrastRatio(fg, bg);
    expect(
      ratio,
      greaterThanOrEqualTo(4.5),
      reason: '$name $label contrast ${ratio.toStringAsFixed(2)}:1 is below WCAG AA 4.5:1',
    );
  }
}

void main() {
  group('AppColorsExtension WCAG 2.2 AA contrast', () {
    test('lightColors semantic pairs pass >= 4.5:1', () {
      _assertPaletteWcagAa('lightColors', lightColors);
    });

    test('darkColors semantic pairs pass >= 4.5:1', () {
      _assertPaletteWcagAa('darkColors', darkColors);
    });

    test('oledDarkColors semantic pairs pass >= 4.5:1', () {
      _assertPaletteWcagAa('oledDarkColors', oledDarkColors);
    });

    test('lightColors accent text on background/surface passes >= 4.5:1', () {
      for (final (label, accent) in [
        ('primary', lightColors.primary),
        ('secondary', lightColors.secondary),
        ('tertiary', lightColors.tertiary),
        ('error', lightColors.error),
        ('success', lightColors.success),
        ('warning', lightColors.warning),
      ]) {
        expect(
          _contrastRatio(accent, lightColors.background),
          greaterThanOrEqualTo(4.5),
          reason: 'light $label on background',
        );
        expect(
          _contrastRatio(accent, lightColors.surface),
          greaterThanOrEqualTo(4.5),
          reason: 'light $label on surface',
        );
      }
    });
  });

  group('AppTheme component tokens', () {
    testWidgets('FAB theme uses pill shape and onPrimaryContainer foreground', (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final theme = AppTheme.buildTheme(brightness: brightness);
        final expected = brightness == Brightness.light ? lightColors : darkColors;
        expect(theme.floatingActionButtonTheme.shape, isA<RoundedRectangleBorder>());
        expect(theme.floatingActionButtonTheme.shape, isNot(isA<CircleBorder>()));
        expect(
          theme.floatingActionButtonTheme.foregroundColor,
          expected.onPrimaryContainer,
        );
      }
    });

    testWidgets('ElevatedButton and FilledButton use labelLg (15px) instead of titleMd (20px)', (tester) async {
      final theme = AppTheme.buildTheme(brightness: Brightness.dark);
      final elevatedSize = theme.elevatedButtonTheme.style?.textStyle?.resolve({})?.fontSize;
      final filledSize = theme.filledButtonTheme.style?.textStyle?.resolve({})?.fontSize;
      expect(elevatedSize, 15);
      expect(filledSize, 15);
    });

    test('context-aware card shadow is softer in light mode than dark mode', () {
      final lightAlpha = AppTheme.cardShadowFor(lightColors).first.color.a;
      final darkAlpha = AppTheme.cardShadowFor(darkColors).first.color.a;
      expect(lightAlpha, lessThan(darkAlpha));
    });
  });
}
