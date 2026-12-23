import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_provider.dart';

const _localePrefKey = 'app_locale_code_v1';

const supportedAppLocales = [
  Locale('en'),
  Locale('hi'),
  Locale('gu'),
];

/// Persists explicit user locale selection (`null` = follow device locale).
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final raw = prefs.getString(_localePrefKey);
  final initial = (raw != null && raw.isNotEmpty) ? Locale(raw) : null;
  return LocaleNotifier(initial, ref);
});

class LocaleNotifier extends StateNotifier<Locale?> {
  final Ref _ref;

  LocaleNotifier(super.initial, this._ref);

  Future<void> setLocale(Locale? locale) async {
    state = locale;
    final prefs = _ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await prefs.remove(_localePrefKey);
    } else {
      await prefs.setString(_localePrefKey, locale.languageCode);
    }
  }
}
