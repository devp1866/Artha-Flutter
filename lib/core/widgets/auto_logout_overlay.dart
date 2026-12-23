import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/auto_logout_provider.dart';

/// Locks the app (NEVER signs out or wipes local data) after either a
/// background timeout or a foreground inactivity period.
class AutoLogoutOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const AutoLogoutOverlay({super.key, required this.child});

  @override
  ConsumerState<AutoLogoutOverlay> createState() => _AutoLogoutOverlayState();
}

class _AutoLogoutOverlayState extends ConsumerState<AutoLogoutOverlay>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  Timer? _inactivityTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resetInactivityTimer());
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _inactivityTimer?.cancel();
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      _checkBackgroundLock();
      _resetInactivityTimer();
    }
  }

  void _checkBackgroundLock() {
    if (_backgroundedAt == null) return;
    final elapsed = DateTime.now().difference(_backgroundedAt!);
    _backgroundedAt = null;

    if (!_shouldEnforceLock()) return;
    final maxDuration =
        Duration(minutes: ref.read(autoLogoutProvider).durationMinutes);
    if (elapsed >= maxDuration) {
      ref.read(appLockedProvider.notifier).state = true;
    }
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (!mounted) return;
    final settings = ref.read(autoLogoutProvider);
    if (!settings.isEnabled) return;
    if (ref.read(appLockedProvider)) return;

    final duration = Duration(minutes: settings.durationMinutes);
    _inactivityTimer = Timer(duration, () {
      if (!mounted) return;
      if (_shouldEnforceLock()) {
        ref.read(appLockedProvider.notifier).state = true;
      }
    });
  }

  bool _shouldEnforceLock() {
    final autoLogoutState = ref.read(autoLogoutProvider);
    final authState = ref.read(authProvider);
    final hasSession = Supabase.instance.client.auth.currentSession != null;
    return autoLogoutState.isEnabled &&
        hasSession &&
        authState.status != AuthStatus.unauthenticated;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AutoLogoutState>(autoLogoutProvider, (_, __) {
      _resetInactivityTimer();
    });
    ref.listen<bool>(appLockedProvider, (_, isLocked) {
      if (!isLocked) {
        _resetInactivityTimer();
      } else {
        _inactivityTimer?.cancel();
      }
    });

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetInactivityTimer(),
      onPointerMove: (_) => _resetInactivityTimer(),
      child: widget.child,
    );
  }
}
