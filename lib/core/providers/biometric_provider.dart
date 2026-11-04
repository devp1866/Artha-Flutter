import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/theme_provider.dart';

final biometricEnabledProvider = NotifierProvider<BiometricNotifier, bool>(() {
  return BiometricNotifier();
});

class BiometricNotifier extends Notifier<bool> {
  static const _biometricKey = 'biometric_enabled';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    // Default to true (ON) as requested
    return prefs.getBool(_biometricKey) ?? true;
  }

  Future<void> toggle(bool value) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_biometricKey, value);
    state = value;
  }
}

final biometricTimeoutProvider = StateNotifierProvider<BiometricTimeoutNotifier, int>((ref) {
  return BiometricTimeoutNotifier(ref);
});

class BiometricTimeoutNotifier extends StateNotifier<int> {
  final Ref ref;
  static const _timeoutKey = 'biometric_lock_timeout_seconds';

  BiometricTimeoutNotifier(this.ref) : super(0) {
    _load();
  }

  void _load() {
    final prefs = ref.read(sharedPreferencesProvider);
    state = prefs.getInt(_timeoutKey) ?? 0;
  }

  Future<void> setTimeout(int seconds) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(_timeoutKey, seconds);
    state = seconds;
  }
}
