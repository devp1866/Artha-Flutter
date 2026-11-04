import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(() {
  return ThemeNotifier();
});

class ThemeNotifier extends Notifier<ThemeMode> {
  static const _themeKey = 'theme_mode';

  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final themeString = prefs.getString(_themeKey);
    return _parseThemeMode(themeString);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_themeKey, mode.name);
    state = mode;
  }

  Future<void> toggle() async {
    final nextMode = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    await setThemeMode(nextMode);
  }

  ThemeMode _parseThemeMode(String? themeString) {
    switch (themeString) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }
}

final oledModeProvider = StateNotifierProvider<OledModeNotifier, bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return OledModeNotifier(prefs);
});

class OledModeNotifier extends StateNotifier<bool> {
  static const _oledKey = 'oled_mode';
  final SharedPreferences _prefs;

  OledModeNotifier(this._prefs) : super(_prefs.getBool(_oledKey) ?? false);

  Future<void> toggle() async {
    state = !state;
    await _prefs.setBool(_oledKey, state);
  }

  Future<void> setOled(bool value) async {
    state = value;
    await _prefs.setBool(_oledKey, value);
  }
}
