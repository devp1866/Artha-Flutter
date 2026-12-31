import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/app_lock_provider.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../settings/screens/password_confirm_dialog.dart';
import '../providers/auth_provider.dart';

class BiometricLockOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const BiometricLockOverlay({super.key, required this.child});

  @override
  ConsumerState<BiometricLockOverlay> createState() =>
      _BiometricLockOverlayState();
}

/// Pure guard deciding whether returning to the foreground should automatically
/// open the system biometric prompt. Prevents infinite open/shut loops after a
/// user cancels, fails, or Android delivers a trailing `resumed` event right
/// after `BiometricPrompt` closes.
bool shouldAutoPromptBiometricOnResume({
  required bool isLocked,
  required bool isAuthenticating,
  required bool awaitingManualRetry,
  required DateTime? lastPromptEndedAt,
  required DateTime now,
  Duration cooldown = const Duration(seconds: 2),
}) {
  if (!isLocked || isAuthenticating || awaitingManualRetry) return false;
  if (lastPromptEndedAt != null &&
      now.difference(lastPromptEndedAt) < cooldown) {
    return false;
  }
  return true;
}

class _BiometricLockOverlayState extends ConsumerState<BiometricLockOverlay>
    with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _awaitingManualRetry = false;
  bool _hardwareUnavailable = false;
  String? _statusMessage;
  DateTime? _backgroundedAt;
  DateTime? _lastPromptEndedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkInitialLock();
    });
  }

  void _checkInitialLock() {
    final session = Supabase.instance.client.auth.currentSession;
    final isBiometricEnabled = ref.read(biometricEnabledProvider);
    if (session != null && isBiometricEnabled) {
      _lockAndAuthenticate();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = Supabase.instance.client.auth.currentSession;
    final isBiometricEnabled = ref.read(biometricEnabledProvider);
    if (session == null || !isBiometricEnabled) return;

    final now = DateTime.now();

    // Ignore lifecycle transitions caused by the system biometric prompt itself
    if (_isAuthenticating) return;
    if (_lastPromptEndedAt != null &&
        now.difference(_lastPromptEndedAt!) < const Duration(seconds: 2)) {
      if (state == AppLifecycleState.resumed) {
        _backgroundedAt = null;
      }
      return;
    }

    // Track both `hidden` (iOS/multitasking/desktop) and `paused` (background)
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= now;
      if (!_isLocked) {
        setState(() {
          _isLocked = true;
          _awaitingManualRetry = false;
          _statusMessage = null;
        });
        ref.read(appLockedProvider.notifier).state = true;
      }
    } else if (state == AppLifecycleState.resumed) {
      final timeoutSeconds = ref.read(biometricTimeoutProvider);
      if (_backgroundedAt != null) {
        final elapsedSeconds = now.difference(_backgroundedAt!).inSeconds;
        _backgroundedAt = null;

        if (elapsedSeconds >= timeoutSeconds) {
          if (shouldAutoPromptBiometricOnResume(
            isLocked: true,
            isAuthenticating: _isAuthenticating,
            awaitingManualRetry: _awaitingManualRetry,
            lastPromptEndedAt: _lastPromptEndedAt,
            now: now,
          )) {
            _lockAndAuthenticate();
          }
        } else if (!_awaitingManualRetry) {
          if (_isLocked) {
            setState(() {
              _isLocked = false;
              _statusMessage = null;
            });
            ref.read(appLockedProvider.notifier).state = false;
          }
        }
      } else if (shouldAutoPromptBiometricOnResume(
        isLocked: _isLocked,
        isAuthenticating: _isAuthenticating,
        awaitingManualRetry: _awaitingManualRetry,
        lastPromptEndedAt: _lastPromptEndedAt,
        now: now,
      )) {
        _lockAndAuthenticate();
      }
    }
  }

  Future<void> _lockAndAuthenticate({bool manualTrigger = false}) async {
    if (_isAuthenticating || !mounted) return;
    if (!manualTrigger && _awaitingManualRetry) return;

    setState(() {
      _isLocked = true;
      _awaitingManualRetry = false;
      _hardwareUnavailable = false;
      _statusMessage = null;
    });
    ref.read(appLockedProvider.notifier).state = true;
    _isAuthenticating = true;

    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();

      if (!canCheck && !isSupported) {
        // Do NOT silently unlock! Offer account-password fallback instead.
        if (mounted) {
          setState(() {
            _hardwareUnavailable = true;
            _awaitingManualRetry = true;
            _statusMessage =
                'No device biometrics or screen lock detected. Verify with your account password to unlock.';
          });
        }
        return;
      }

      final authenticated = await _auth.authenticate(
        localizedReason: 'Authenticate to access your finances',
        options: const AuthenticationOptions(
          stickyAuth: false,
          biometricOnly: false, // Allows device PIN / passcode fallback
          useErrorDialogs: true,
        ),
      );

      if (authenticated) {
        AppHaptics.lightImpact();
        if (mounted) {
          setState(() {
            _isLocked = false;
            _awaitingManualRetry = false;
            _hardwareUnavailable = false;
            _statusMessage = null;
            _backgroundedAt = null;
          });
          ref.read(appLockedProvider.notifier).state = false;
        }
      } else {
        AppHaptics.heavyImpact();
        if (mounted) {
          setState(() {
            _awaitingManualRetry = true;
            _statusMessage = 'Authentication canceled. Tap below to unlock.';
          });
        }
      }
    } on PlatformException catch (e) {
      AppHaptics.heavyImpact();
      if (mounted) {
        final code = e.code.toLowerCase();
        if (code.contains('notavailable') ||
            code.contains('notenrolled') ||
            code.contains('passcodenotset')) {
          setState(() {
            _hardwareUnavailable = true;
            _awaitingManualRetry = true;
            _statusMessage =
                'Device screen lock is unavailable. Unlock with your Artha account password.';
          });
        } else {
          setState(() {
            _awaitingManualRetry = true;
            _statusMessage = 'Authentication interrupted. Tap below to retry.';
          });
        }
      }
    } catch (_) {
      AppHaptics.heavyImpact();
      if (mounted) {
        setState(() {
          _awaitingManualRetry = true;
          _statusMessage = 'Authentication interrupted. Tap below to retry.';
        });
      }
    } finally {
      _lastPromptEndedAt = DateTime.now();
      _isAuthenticating = false;
    }
  }

  Future<void> _unlockWithPassword() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PasswordConfirmDialog(
        description:
            'Verify your account password to unlock Artha.',
      ),
    );
    if (confirmed == true && mounted) {
      AppHaptics.lightImpact();
      setState(() {
        _isLocked = false;
        _awaitingManualRetry = false;
        _hardwareUnavailable = false;
        _statusMessage = null;
        _backgroundedAt = null;
      });
      ref.read(appLockedProvider.notifier).state = false;
    }
  }

  Future<void> _confirmSignOutFromLock() async {
    AppHaptics.selectionClick();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final pendingCount = userId != null
        ? ref.read(offlineCacheServiceProvider).getPendingCount(userId)
        : 0;
    final warning = unsyncedSignOutWarning(pendingCount);
    if (warning != null && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unsynced Changes'),
          content: Text(warning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'Sign Out Anyway',
                style: TextStyle(color: context.appColors.error),
              ),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    setState(() => _isLocked = false);
    ref.read(appLockedProvider.notifier).state = false;
    await ref.read(authProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appLockedProvider, (prev, next) {
      if (next && !_isLocked && mounted) {
        final isBiometricEnabled = ref.read(biometricEnabledProvider);
        if (isBiometricEnabled) {
          _lockAndAuthenticate(manualTrigger: true);
        } else {
          setState(() {
            _isLocked = true;
            _awaitingManualRetry = true;
            _hardwareUnavailable = true;
            _statusMessage =
                'Locked after inactivity. Verify your account password to continue.';
          });
        }
      }
    });

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_isLocked,
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.fast),
              switchInCurve: AppMotion.curveOf(context, AppMotion.standard),
              switchOutCurve: AppMotion.curveOf(context, AppMotion.exit),
              child: !_isLocked
                  ? const SizedBox.shrink(key: ValueKey('lock_hidden'))
                  : Material(
                      key: const ValueKey('lock_visible'),
                      color: context.appColors.background,
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: context.appColors.primaryContainer
                                .withValues(alpha: 0.2),
                            boxShadow: [
                              BoxShadow(
                                color: context.appColors.primary
                                    .withValues(alpha: 0.15),
                                blurRadius: 40,
                                spreadRadius: 10,
                              ),
                            ],
                          ),
                          child: Icon(
                            _hardwareUnavailable
                                ? Icons.password_rounded
                                : Icons.fingerprint_rounded,
                            size: 72,
                            color: context.appColors.primary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        Text(
                          'Artha is Locked',
                          style: AppTextStyles.headlineLgMobile(
                              color: context.appColors.onSurface),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _statusMessage ??
                              'Authenticate to access your financial records',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyLg(
                              color: context.appColors.onSurfaceVariant),
                        ),
                        const SizedBox(height: AppSpacing.xxl * 1.5),
                        if (!_hardwareUnavailable) ...[
                          ElevatedButton.icon(
                            onPressed: () =>
                                _lockAndAuthenticate(manualTrigger: true),
                            icon: const Icon(Icons.lock_open_rounded, size: 20),
                            label: const Text(
                              'Unlock with Biometrics or PIN',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  context.appColors.primaryContainer,
                              foregroundColor:
                                  context.appColors.onPrimaryContainer,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 28, vertical: 16),
                              shape: RoundedRectangleBorder(
                                  borderRadius: AppRadius.pill),
                              elevation: 4,
                              shadowColor: context.appColors.primaryContainer
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        OutlinedButton.icon(
                          onPressed: _unlockWithPassword,
                          icon: const Icon(Icons.key_rounded, size: 18),
                          label: const Text('Unlock with Account Password'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 22, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.pill),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextButton(
                          onPressed: _confirmSignOutFromLock,
                          child: Text(
                            'Sign out of account',
                            style: AppTextStyles.bodySm(
                                color: context.appColors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
      ],
    );
  }
}
