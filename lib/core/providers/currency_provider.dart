import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/theme_provider.dart';

const String _currencyKey = 'app_currency_code';

class CurrencyNotifier extends StateNotifier<String> {
  final Ref ref;

  CurrencyNotifier(this.ref) : super('USD') {
    _loadCurrency();
  }

  void _loadCurrency() {
    final prefs = ref.read(sharedPreferencesProvider);
    final savedCode = prefs.getString(_currencyKey);
    if (savedCode != null) {
      state = savedCode;
    }
  }

  Future<void> setCurrency(String code) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_currencyKey, code);
    state = code;
  }
}

final currencyProvider = StateNotifierProvider<CurrencyNotifier, String>((ref) {
  return CurrencyNotifier(ref);
});
