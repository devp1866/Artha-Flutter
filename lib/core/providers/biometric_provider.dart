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
