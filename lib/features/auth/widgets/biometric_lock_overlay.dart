import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/biometric_provider.dart';
import '../../../core/theme/app_theme.dart';

class BiometricLockOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const BiometricLockOverlay({super.key, required this.child});

  @override
  ConsumerState<BiometricLockOverlay> createState() => _BiometricLockOverlayState();
}

class _BiometricLockOverlayState extends ConsumerState<BiometricLockOverlay> with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _isLocked = false;
  bool _isAuthenticating = false;
  DateTime? _backgroundedAt;

  // Wait 30 seconds before requiring unlock
  static const Duration _lockTimeout = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Attempt initial lock on startup if enabled and logged in
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndLock();
    });
  }

  void _checkAndLock() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null && ref.read(biometricEnabledProvider)) {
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
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || !ref.read(biometricEnabledProvider)) return;

    if (_isAuthenticating) return;

    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      // App went to background
      if (!_isLocked) {
        _backgroundedAt = DateTime.now();
        // Instantly obscure the screen to prevent data flashing in the app switcher
        setState(() => _isLocked = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      // App came to foreground
      if (_backgroundedAt != null) {
        final timeInBackground = DateTime.now().difference(_backgroundedAt!);
        _backgroundedAt = null;

        if (timeInBackground > _lockTimeout) {
          _lockAndAuthenticate();
        } else {
          // Unlock immediately if within grace period
          setState(() => _isLocked = false);
        }
      }
      // If _backgroundedAt is null, it means the app was already locked.
      // We just leave it locked and let the user press the 'Unlock' button manually
      // to avoid any infinite prompt loops from the OS.
    }
  }

  Future<void> _lockAndAuthenticate() async {
    if (_isAuthenticating) return;
    
    setState(() => _isLocked = true);
    _isAuthenticating = true;

    try {
      final canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final canAuthenticate = canAuthenticateWithBiometrics || await _auth.isDeviceSupported();

      if (!canAuthenticate) {
        // Fallback gracefully if device has no biometric hardware
        setState(() => _isLocked = false);
        return;
      }

      final authenticated = await _auth.authenticate(
        localizedReason: 'Please authenticate to access Artha',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // Allow PIN fallback
        ),
      );

      if (authenticated) {
        HapticFeedback.lightImpact(); // Success
        setState(() => _isLocked = false);
      } else {
        HapticFeedback.heavyImpact(); // Failed attempt
      }
    } catch (e) {
      HapticFeedback.heavyImpact(); // Error or canceled
      // Ignore exceptions (e.g., user canceled, etc.) - screen remains locked
    } finally {
      _isAuthenticating = false;
      _backgroundedAt = null;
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
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Premium icon with glow
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.appColors.primaryContainer.withValues(alpha: 0.2),
                        boxShadow: [
                          BoxShadow(
                            color: context.appColors.primary.withValues(alpha: 0.15),
                            blurRadius: 40,
                            spreadRadius: 10,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.fingerprint_rounded,
                        size: 80,
                        color: context.appColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      'Welcome back',
                      style: AppTextStyles.headlineLgMobile(color: context.appColors.onSurface),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Verify your identity to continue',
                      style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.xxl * 1.5),
                    ElevatedButton.icon(
                      onPressed: _lockAndAuthenticate,
                      icon: const Icon(Icons.lock_open_rounded, size: 20),
                      label: const Text('Unlock Artha', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.appColors.primaryContainer,
                        foregroundColor: context.appColors.onPrimaryContainer,
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                        elevation: 4,
                        shadowColor: context.appColors.primaryContainer.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
