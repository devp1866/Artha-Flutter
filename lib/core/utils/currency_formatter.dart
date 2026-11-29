import 'dart:ui' show Locale;
import 'package:intl/intl.dart';

const List<String> supportedCurrencies = [
  'USD',
  'EUR',
  'GBP',
  'INR',
  'JPY',
  'AUD',
  'CAD',
];

const Map<String, String> _countryToCurrency = {
  'IN': 'INR',
  'US': 'USD',
  'GB': 'GBP',
  'UK': 'GBP',
  'JP': 'JPY',
  'AU': 'AUD',
  'CA': 'CAD',
  'DE': 'EUR',
  'FR': 'EUR',
  'ES': 'EUR',
  'IT': 'EUR',
  'NL': 'EUR',
  'IE': 'EUR',
  'AT': 'EUR',
  'PT': 'EUR',
  'FI': 'EUR',
  'BE': 'EUR',
  'GR': 'EUR',
};

/// Infers a sensible default currency code from the device [locale].
String inferCurrencyFromLocale(Locale? locale, {String fallback = 'USD'}) {
  final country = locale?.countryCode?.toUpperCase();
  if (country != null && _countryToCurrency.containsKey(country)) {
    return _countryToCurrency[country]!;
  }
  final lang = locale?.languageCode.toLowerCase();
  if (lang == 'hi' || lang == 'ta' || lang == 'te' || lang == 'mr' || lang == 'bn' || lang == 'kn' || lang == 'ml' || lang == 'gu') {
    return 'INR';
  }
  if (lang == 'ja') return 'JPY';
  return supportedCurrencies.contains(fallback) ? fallback : 'USD';
}

/// Formats a financial [amount] according to [currencyCode] with locale awareness.
/// For INR, uses the Indian numbering system (Lakhs & Crores: e.g. ₹1,50,000.00).
String formatCurrency(double amount, String currencyCode, {bool isMasked = false}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••••';
  }

  final locale = currencyCode.toUpperCase() == 'INR' ? 'en_IN' : 'en_US';
  final format = NumberFormat.simpleCurrency(name: currencyCode, locale: locale);
  return format.format(amount);
}

/// Whole-unit currency formatting without decimal places (e.g. ₹1,25,000).
String formatCurrencyWhole(
  double amount,
  String currencyCode, {
  bool isMasked = false,
}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••••';
  }

  final locale = currencyCode.toUpperCase() == 'INR' ? 'en_IN' : 'en_US';
  final format = NumberFormat.currency(
    locale: locale,
    symbol: symbol,
    decimalDigits: 0,
  );
  return format.format(amount);
}

/// Compact currency formatting for charts, cards, and summaries (e.g. ₹1.5L, ₹25k, $2.5M).
String formatCompactCurrency(double amount, String currencyCode, {bool isMasked = false}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••';
  }

  final isNegative = amount < 0;
  final abs = amount.abs();

  if (currencyCode.toUpperCase() == 'INR') {
    if (abs >= 10000000) {
      final cr = abs / 10000000;
      final formatted = cr.truncateToDouble() == cr ? cr.toInt().toString() : cr.toStringAsFixed(1);
      return '${isNegative ? '-' : ''}$symbol${formatted}Cr';
    } else if (abs >= 100000) {
      final l = abs / 100000;
      final formatted = l.truncateToDouble() == l ? l.toInt().toString() : l.toStringAsFixed(1);
      return '${isNegative ? '-' : ''}$symbol${formatted}L';
    } else if (abs >= 1000) {
      final k = abs / 1000;
      final formatted = k.truncateToDouble() == k ? k.toInt().toString() : k.toStringAsFixed(1);
      return '${isNegative ? '-' : ''}$symbol${formatted}k';
    }
  } else {
    if (abs >= 1000000) {
      final m = abs / 1000000;
      final formatted = m.truncateToDouble() == m ? m.toInt().toString() : m.toStringAsFixed(1);
      return '${isNegative ? '-' : ''}$symbol${formatted}M';
    } else if (abs >= 1000) {
      final k = abs / 1000;
      final formatted = k.truncateToDouble() == k ? k.toInt().toString() : k.toStringAsFixed(1);
      return '${isNegative ? '-' : ''}$symbol${formatted}k';
    }
  }

  return formatCurrency(amount, currencyCode);
}

/// Returns the display symbol for a given currency code.
String getCurrencySymbol(String currencyCode) {
  switch (currencyCode.toUpperCase()) {
    case 'INR':
      return '₹';
    case 'USD':
      return '\$';
    case 'EUR':
      return '€';
    case 'GBP':
      return '£';
    case 'JPY':
      return '¥';
    default:
      return NumberFormat.simpleCurrency(name: currencyCode).currencySymbol;
  }
}
