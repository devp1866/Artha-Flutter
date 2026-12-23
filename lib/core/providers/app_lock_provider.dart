import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tracks whether the app UI is locked due to biometric lock, background
/// timeout, or foreground inactivity.
///
/// Locking NEVER signs the user out or wipes local data.
final appLockedProvider = StateProvider<bool>((ref) => false);

/// Returns a user-facing warning message when [pendingCount] > 0 before an
/// explicit sign-out, or `null` when everything is already synced.
String? unsyncedSignOutWarning(int pendingCount) {
  if (pendingCount <= 0) return null;
  final itemWord = pendingCount == 1 ? 'change' : 'changes';
  return 'You have $pendingCount unsynced $itemWord stored only on this device. '
      'Signing out clears local data and those $itemWord will be permanently lost.';
}
