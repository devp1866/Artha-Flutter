import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/theme_provider.dart';

class AutoLogoutState {
  final bool isEnabled;
  final int durationMinutes;

  const AutoLogoutState({
    required this.isEnabled,
    required this.durationMinutes,
  });

  AutoLogoutState copyWith({
    bool? isEnabled,
    int? durationMinutes,
  }) {
    return AutoLogoutState(
      isEnabled: isEnabled ?? this.isEnabled,
      durationMinutes: durationMinutes ?? this.durationMinutes,
    );
  }
}

class AutoLogoutNotifier extends StateNotifier<AutoLogoutState> {
  final SharedPreferences _prefs;
  static const _enabledKey = 'auto_logout_enabled';
  static const _durationKey = 'auto_logout_duration';

  AutoLogoutNotifier(this._prefs)
      : super(AutoLogoutState(
          isEnabled: _prefs.getBool(_enabledKey) ?? true,
          durationMinutes: _prefs.getInt(_durationKey) ?? 15,
        ));

  Future<void> setEnabled(bool enabled) async {
    await _prefs.setBool(_enabledKey, enabled);
    state = state.copyWith(isEnabled: enabled);
  }

  Future<void> setDuration(int minutes) async {
    await _prefs.setInt(_durationKey, minutes);
    state = state.copyWith(durationMinutes: minutes);
  }
}

final autoLogoutProvider = StateNotifierProvider<AutoLogoutNotifier, AutoLogoutState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AutoLogoutNotifier(prefs);
});
