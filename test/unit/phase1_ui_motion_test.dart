import 'dart:io';

import 'package:artha/core/theme/app_motion.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/core/widgets/motion/animated_money_text.dart';
import 'package:artha/core/widgets/motion/press_scale.dart';
import 'package:artha/core/widgets/motion/smooth_state_switcher.dart';
import 'package:artha/core/widgets/motion/staggered_entrance.dart';
import 'package:artha/core/widgets/shimmer_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    theme: AppTheme.buildTheme(brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('AppMotion helpers', () {
    testWidgets('returns zero duration and linear curve when reduced motion is on', (tester) async {
      late Duration resolvedDuration;
      late Curve resolvedCurve;
      late bool isReduced;

      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) {
              isReduced = AppMotion.reduced(context);
              resolvedDuration = AppMotion.of(context, AppMotion.medium);
              resolvedCurve = AppMotion.curveOf(context, AppMotion.standard);
              return const SizedBox.shrink();
            },
          ),
          disableAnimations: true,
        ),
      );

      expect(isReduced, isTrue);
      expect(resolvedDuration, Duration.zero);
      expect(resolvedCurve, Curves.linear);
    });

    testWidgets('returns normal duration and curve when animations are enabled', (tester) async {
      late Duration resolvedDuration;
      late Curve resolvedCurve;
      late bool isReduced;

      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) {
              isReduced = AppMotion.reduced(context);
              resolvedDuration = AppMotion.of(context, AppMotion.medium);
              resolvedCurve = AppMotion.curveOf(context, AppMotion.standard);
              return const SizedBox.shrink();
            },
          ),
          disableAnimations: false,
        ),
      );

      expect(isReduced, isFalse);
      expect(resolvedDuration, AppMotion.medium);
      expect(resolvedCurve, AppMotion.standard);
    });
  });

  group('Motion primitives', () {
    testWidgets('PressScale triggers onTap immediately and skips AnimatedScale when reduced', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          PressScale(
            child: ElevatedButton(
              onPressed: () => tapped = true,
              child: const Text('Tap me'),
            ),
          ),
          disableAnimations: true,
        ),
      );

      expect(find.byType(AnimatedScale), findsNothing);
      await tester.tap(find.text('Tap me'));
      expect(tapped, isTrue);
    });

    testWidgets('SmoothStateSwitcher swaps keyed children cleanly', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SmoothStateSwitcher(
            child: Text('Loading', key: ValueKey('loading')),
          ),
        ),
      );
      expect(find.text('Loading'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const SmoothStateSwitcher(
            child: Text('Loaded', key: ValueKey('loaded')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Loaded'), findsOneWidget);
      expect(find.text('Loading'), findsNothing);
    });

    testWidgets('AnimatedMoneyText exposes final semantics label and snaps when reduced', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const AnimatedMoneyText(
            amount: Money.fromMinorUnits(123450),
            currencyCode: 'INR',
            style: TextStyle(fontSize: 24),
          ),
          disableAnimations: true,
        ),
      );

      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.text('₹1,234.50'), findsOneWidget);
      final semantics = tester.getSemantics(find.byType(AnimatedMoneyText));
      expect(semantics.label, '₹1,234.50');
    });

    testWidgets('AnimatedMoneyText animates with tabular figures when enabled', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const AnimatedMoneyText(
            amount: Money.fromMinorUnits(50000),
            currencyCode: 'INR',
            style: TextStyle(fontSize: 24),
          ),
          disableAnimations: false,
        ),
      );

      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.data, '₹500.00');
      expect(text.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    testWidgets('StaggeredEntrance renders immediately without delay when reduced', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const StaggeredEntrance(
            index: 5,
            child: Text('Hello'),
          ),
          disableAnimations: true,
        ),
      );
      expect(find.byType(AnimatedOpacity), findsNothing);
      expect(find.text('Hello'), findsOneWidget);
    });

    testWidgets('ShimmerBox wraps in RepaintBoundary and stops animation when reduced', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ShimmerBox(width: 100, height: 24),
          disableAnimations: true,
        ),
      );
      expect(
        find.descendant(
          of: find.byType(ShimmerBox),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ShimmerBox),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );
    });
  });

  group('Phase 1 architectural guardrails', () {
    test('app_router gates debugLogDiagnostics behind kDebugMode and uses AppPageTransitions', () {
      final src = File('lib/core/router/app_router.dart').readAsStringSync();
      expect(src.contains('debugLogDiagnostics: kDebugMode'), isTrue);
      expect(src.contains('debugLogDiagnostics: true'), isFalse);
      expect(src.contains('AppPageTransitions.modalSheetSlideUp'), isTrue);
      expect(src.contains('AppPageTransitions.sharedAxisPush'), isTrue);
      expect(src.contains('AppPageTransitions.crossFade'), isTrue);
    });

    test('MainShell uses primaryContainer/onPrimaryContainer FAB and post-frame page sync', () {
      final src = File('lib/features/shell/main_shell.dart').readAsStringSync();
      expect(src.contains('_schedulePageSync(currentIndex)'), isTrue);
      expect(src.contains('color: colors.primaryContainer'), isTrue);
      expect(src.contains('color: colors.onPrimaryContainer'), isTrue);
    });

    test('HistoryScreen date range picker uses active theme ColorScheme (no hardcoded dark)', () {
      final src = File('lib/features/history/screens/history_screen.dart').readAsStringSync();
      expect(src.contains('ColorScheme.dark('), isFalse);
      expect(src.contains('Theme.of(ctx).colorScheme.copyWith'), isTrue);
    });

    test('InsightsScreen keeps NeverScrollableScrollPhysics on inner TabBarView', () {
      final src = File('lib/features/insights/screens/insights_screen.dart').readAsStringSync();
      expect(src.contains('NeverScrollableScrollPhysics()'), isTrue);
    });
  });
}
