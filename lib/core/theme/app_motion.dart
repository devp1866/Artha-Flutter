import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Centralized motion tokens and reduced-motion helpers for Artha.
///
/// All animations and transitions across the app should resolve durations and
/// curves through [AppMotion.of] and [AppMotion.curveOf] so the OS
/// "Remove animations" / reduced-motion preference is respected uniformly.
abstract final class AppMotion {
  /// No animation (reduced-motion fallback).
  static const Duration instant = Duration.zero;

  /// Micro-interactions: tap press scale, chip selection, toggles.
  static const Duration fast = Duration(milliseconds: 150);

  /// Standard transitions: state crossfades, sheet/tab shifts, badges.
  static const Duration medium = Duration(milliseconds: 240);

  /// Route pushes and expand/collapse sections.
  static const Duration slow = Duration(milliseconds: 320);

  /// Currency and score roll-up animations (capped snappy).
  static const Duration counter = Duration(milliseconds: 450);

  /// Primary enter / settle curve.
  static const Curve standard = Curves.easeOutCubic;

  /// Symmetric curve for morphs, expansions, and cross-slides.
  static const Curve emphasized = Curves.easeInOutCubic;

  /// Crisp exit curve.
  static const Curve exit = Curves.easeInCubic;

  /// Returns true when the platform requests reduced/disabled animations.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// Returns [normal], or [Duration.zero] when reduced motion is enabled.
  static Duration of(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;

  /// Returns [normal], or [Curves.linear] when reduced motion is enabled.
  static Curve curveOf(BuildContext context, Curve normal) =>
      reduced(context) ? Curves.linear : normal;
}

/// Shared GoRouter page transition builders that respect reduced motion and RTL.
abstract final class AppPageTransitions {
  /// Subtle vertical slide-up + fade for creation/modal routes.
  static CustomTransitionPage<void> modalSheetSlideUp(
    GoRouterState state,
    Widget child,
  ) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (AppMotion.reduced(context)) return child;
        final fade = CurvedAnimation(
          parent: animation,
          curve: AppMotion.standard,
          reverseCurve: AppMotion.exit,
        );
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: animation,
            curve: AppMotion.standard,
            reverseCurve: AppMotion.exit,
          ),
        );
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(position: slide, child: child),
        );
      },
    );
  }

  /// Editorial fade + subtle horizontal shift for push detail/settings routes.
  /// Flips horizontal direction automatically for RTL locales.
  static CustomTransitionPage<void> sharedAxisPush(
    GoRouterState state,
    Widget child,
  ) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (AppMotion.reduced(context)) return child;
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final beginX = isRtl ? -0.05 : 0.05;
        final curve = CurvedAnimation(
          parent: animation,
          curve: AppMotion.emphasized,
          reverseCurve: AppMotion.exit,
        );
        final slide = Tween<Offset>(
          begin: Offset(beginX, 0),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: animation,
            curve: AppMotion.standard,
            reverseCurve: AppMotion.exit,
          ),
        );
        return FadeTransition(
          opacity: curve,
          child: SlideTransition(position: slide, child: child),
        );
      },
    );
  }

  /// Pure crossfade for auth swaps, onboarding, and full-screen summaries.
  static CustomTransitionPage<void> crossFade(
    GoRouterState state,
    Widget child,
  ) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (AppMotion.reduced(context)) return child;
        final fade = CurvedAnimation(
          parent: animation,
          curve: AppMotion.standard,
          reverseCurve: AppMotion.exit,
        );
        return FadeTransition(opacity: fade, child: child);
      },
    );
  }
}
