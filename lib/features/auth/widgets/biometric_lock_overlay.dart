import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';

class BiometricLockOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const BiometricLockOverlay({super.key, required this.child});

  @override
  ConsumerState<BiometricLockOverlay> createState() => _BiometricLockOverlayState();
}

class _BiometricLockOverlayState extends ConsumerState<BiometricLockOverlay>
    with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _isLocked = false;
  bool _isAuthenticating = false;
  DateTime? _backgroundedAt;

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

    // Ignore lifecycle transitions caused by the biometric modal itself
    if (_isAuthenticating) return;

    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
      if (!_isLocked) {
        setState(() => _isLocked = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      final timeoutSeconds = ref.read(biometricTimeoutProvider);
      if (_backgroundedAt != null) {
        final elapsedSeconds =
            DateTime.now().difference(_backgroundedAt!).inSeconds;
        _backgroundedAt = null;

        if (elapsedSeconds >= timeoutSeconds) {
          _lockAndAuthenticate();
        } else {
          // Within grace period
          if (_isLocked) {
            setState(() => _isLocked = false);
          }
        }
      } else if (_isLocked) {
        // App is still locked (cold start or previous failed auth) -> auto-prompt
        _lockAndAuthenticate();
      }
    }
  }

  Future<void> _lockAndAuthenticate() async {
    if (_isAuthenticating || !mounted) return;

    setState(() => _isLocked = true);
    _isAuthenticating = true;

    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();

      if (!canCheck && !isSupported) {
        // Device lacks biometric or passcode hardware
        if (mounted) setState(() => _isLocked = false);
        return;
      }

      final authenticated = await _auth.authenticate(
        localizedReason: 'Authenticate to access your finances',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // Allows device PIN / passcode fallback
          useErrorDialogs: true,
        ),
      );

      if (authenticated) {
        AppHaptics.lightImpact();
        if (mounted) setState(() => _isLocked = false);
      } else {
        AppHaptics.heavyImpact();
      }
    } catch (_) {
      AppHaptics.heavyImpact();
    } finally {
      if (mounted) {
        _isAuthenticating = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_isLocked)
          Positioned.fill(
            child: Material(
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
                            Icons.fingerprint_rounded,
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
                          'Authenticate to access your financial records',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyLg(
                              color: context.appColors.onSurfaceVariant),
                        ),
                        const SizedBox(height: AppSpacing.xxl * 1.5),
                        ElevatedButton.icon(
                          onPressed: _lockAndAuthenticate,
                          icon: const Icon(Icons.lock_open_rounded, size: 20),
                          label: const Text(
                            'Unlock with Biometrics or PIN',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.appColors.primaryContainer,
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
                        const SizedBox(height: AppSpacing.lg),
                        TextButton(
                          onPressed: () {
                            AppHaptics.selectionClick();
                            ref.read(authProvider.notifier).signOut();
                          },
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
      ],
    );
  }
}
