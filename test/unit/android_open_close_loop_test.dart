import 'dart:io';

import 'package:artha/features/auth/widgets/biometric_lock_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android open/shut & flicker loop regression checks', () {
    test('BiometricLockOverlay prevents auto-reprompt loop after cancel/failure', () {
      final src = File('lib/features/auth/widgets/biometric_lock_overlay.dart')
          .readAsStringSync();
      expect(
        src.contains('stickyAuth: false'),
        isTrue,
        reason: 'stickyAuth: true fights the lifecycle observer on Android',
      );
      expect(
        src.contains('_awaitingManualRetry'),
        isTrue,
        reason: 'Must require manual retry after biometric cancel or failure',
      );
      expect(
        src.contains('_lastPromptEndedAt'),
        isTrue,
        reason: 'Must debounce trailing Android resumed events after prompt closes',
      );
    });

    test('AppSwitcherPrivacyVeil avoids transient inactive blur flashing on Android', () {
      final src = File('lib/features/auth/widgets/app_switcher_privacy_veil.dart')
          .readAsStringSync();
      expect(
        src.contains('defaultTargetPlatform == TargetPlatform.iOS'),
        isTrue,
        reason: 'Only iOS needs veiling on transient inactive state; Android dialogs trigger inactive',
      );
    });

    test('NotificationService guards requestPermissionIfNeeded against stacked sheets', () {
      final src = File('lib/core/services/notification_service.dart')
          .readAsStringSync();
      expect(
        src.contains('_permissionPromptInFlight'),
        isTrue,
        reason: 'Repeated rebuilds must not stack multiple permission sheets',
      );
      expect(
        src.contains('_permissionCheckedThisSession'),
        isTrue,
        reason: 'Check notification permission prompt only once per app session',
      );
    });

    test('HomeScreen does not trigger permission sheet or widget sync on every rebuild', () {
      final src = File('lib/features/home/screens/home_screen.dart')
          .readAsStringSync();
      final buildBody = src.substring(
        src.indexOf('Widget build('),
        src.indexOf('class _HomeStartupEffects'),
      );
      expect(
        buildBody.contains('requestPermissionIfNeeded'),
        isFalse,
        reason: 'Permission prompt must not be scheduled directly in build()',
      );
      expect(
        src.contains('class _HomeStartupEffects'),
        isTrue,
        reason: 'One-time home effects should run from initState, not build()',
      );
    });

    test('main.dart guards ShortcutsService.init so plugin errors cannot crash launch', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(
        src.contains('startup.shortcuts'),
        isTrue,
        reason: 'ShortcutsService.init errors must be caught and reported non-fatally',
      );
    });

    test('Android ProGuard keeps biometric and secure storage classes', () {
      final proguard =
          File('android/app/proguard-rules.pro').readAsStringSync();
      expect(proguard.contains('androidx.biometric.**'), isTrue);
      expect(proguard.contains('com.it_nomads.fluttersecurestorage.**'), isTrue);
    });

    test('Android ProGuard keeps WorkManager Room WorkDatabase_Impl for AGP 9 R8', () {
      final proguard =
          File('android/app/proguard-rules.pro').readAsStringSync();
      expect(
        proguard.contains('androidx.work.impl.WorkDatabase_Impl'),
        isTrue,
        reason: 'AGP 9 R8 strips WorkDatabase_Impl.<init>(), crashing InitializationProvider on launch',
      );
      expect(proguard.contains('extends androidx.room.RoomDatabase'), isTrue);
      expect(proguard.contains('extends androidx.work.InputMerger'), isTrue);
      expect(proguard.contains('extends androidx.startup.Initializer'), isTrue);
    });
  });

  group('shouldAutoPromptBiometricOnResume', () {
    final base = DateTime(2026, 12, 24, 10, 0, 0);

    test('returns false when unlocked or already authenticating', () {
      expect(
        shouldAutoPromptBiometricOnResume(
          isLocked: false,
          isAuthenticating: false,
          awaitingManualRetry: false,
          lastPromptEndedAt: null,
          now: base,
        ),
        isFalse,
      );
      expect(
        shouldAutoPromptBiometricOnResume(
          isLocked: true,
          isAuthenticating: true,
          awaitingManualRetry: false,
          lastPromptEndedAt: null,
          now: base,
        ),
        isFalse,
      );
    });

    test('returns false when awaiting manual retry after cancel/failure', () {
      expect(
        shouldAutoPromptBiometricOnResume(
          isLocked: true,
          isAuthenticating: false,
          awaitingManualRetry: true,
          lastPromptEndedAt: base.subtract(const Duration(minutes: 5)),
          now: base,
        ),
        isFalse,
      );
    });

    test('debounces trailing Android resumed event within 2 seconds', () {
      expect(
        shouldAutoPromptBiometricOnResume(
          isLocked: true,
          isAuthenticating: false,
          awaitingManualRetry: false,
          lastPromptEndedAt: base.subtract(const Duration(milliseconds: 500)),
          now: base,
        ),
        isFalse,
      );
      expect(
        shouldAutoPromptBiometricOnResume(
          isLocked: true,
          isAuthenticating: false,
          awaitingManualRetry: false,
          lastPromptEndedAt: base.subtract(const Duration(seconds: 3)),
          now: base,
        ),
        isTrue,
      );
    });
  });
}
