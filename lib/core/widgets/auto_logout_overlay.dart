import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auto_logout_provider.dart';
import '../../features/auth/providers/auth_provider.dart';

class AutoLogoutOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const AutoLogoutOverlay({super.key, required this.child});

  @override
  ConsumerState<AutoLogoutOverlay> createState() => _AutoLogoutOverlayState();
}

class _AutoLogoutOverlayState extends ConsumerState<AutoLogoutOverlay>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      _checkAutoLogout();
    }
  }

  void _checkAutoLogout() {
    if (_backgroundedAt == null) return;

    final autoLogoutState = ref.read(autoLogoutProvider);
    final authState = ref.read(authProvider);

    // Only apply if enabled, user is authenticated, and a duration is set
    if (autoLogoutState.isEnabled &&
        authState.status == AuthStatus.authenticated) {
      final elapsed = DateTime.now().difference(_backgroundedAt!);
      final maxDuration = Duration(minutes: autoLogoutState.durationMinutes);

      if (elapsed > maxDuration) {
        // Kick user out
        ref.read(authProvider.notifier).signOut();
      }
    }

    _backgroundedAt = null;
  }

  @override
  Widget build(BuildContext context) {
    // Just wrap the child, logic is entirely in the observer
    return widget.child;
  }
}
