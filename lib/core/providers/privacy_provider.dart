import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/theme_provider.dart';

const String _privacyKey = 'privacy_mode_enabled';

class PrivacyModeNotifier extends StateNotifier<bool> {
  final Ref ref;

  PrivacyModeNotifier(this.ref) : super(false) {
    _loadState();
  }

  void _loadState() {
    final prefs = ref.read(sharedPreferencesProvider);
    state = prefs.getBool(_privacyKey) ?? false;
  }

  Future<void> toggle() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final newState = !state;
    await prefs.setBool(_privacyKey, newState);
    state = newState;
  }
}

final privacyModeProvider = StateNotifierProvider<PrivacyModeNotifier, bool>((ref) {
  return PrivacyModeNotifier(ref);
});
