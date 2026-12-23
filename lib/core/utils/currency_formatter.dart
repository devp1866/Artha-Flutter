import 'dart:ui' show Locale;
import 'package:intl/intl.dart';

import 'money.dart';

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
/// Uses integer minor units directly with zero binary floating-point conversion.
String formatCurrency(Money amount, String currencyCode, {bool isMasked = false}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••••';
  }

  final upper = currencyCode.toUpperCase();
  final locale = upper == 'INR' ? 'en_IN' : 'en_US';
  final sign = amount.isNegative ? '-' : '';

  if (upper == 'JPY') {
    final roundedWhole = amount.abs().toRoundedWholeUnits();
    final grouped = NumberFormat.decimalPattern(locale).format(roundedWhole);
    return '$sign$symbol$grouped';
  }

  final absUnits = amount.minorUnits.abs();
  final wholeInt = absUnits ~/ Money.scale;
  final fracStr = (absUnits % Money.scale).toString().padLeft(2, '0');
  final groupedWhole = NumberFormat.decimalPattern(locale).format(wholeInt);
  return '$sign$symbol$groupedWhole.$fracStr';
}

/// Whole-unit currency formatting without decimal places (e.g. ₹1,25,000).
String formatCurrencyWhole(
  Money amount,
  String currencyCode, {
  bool isMasked = false,
}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••••';
  }

  final locale = currencyCode.toUpperCase() == 'INR' ? 'en_IN' : 'en_US';
  final sign = amount.isNegative ? '-' : '';
  final roundedWhole = amount.abs().toRoundedWholeUnits();
  final grouped = NumberFormat.decimalPattern(locale).format(roundedWhole);
  return '$sign$symbol$grouped';
}

/// Compact currency formatting for charts, cards, and summaries (e.g. ₹1.5L, ₹25k, $2.5M).
String formatCompactCurrency(Money amount, String currencyCode, {bool isMasked = false}) {
  final symbol = getCurrencySymbol(currencyCode);
  if (isMasked) {
    return '$symbol••••';
  }

  final sign = amount.isNegative ? '-' : '';
  final absMinor = amount.minorUnits.abs();

  String formatScaled(int unitMinor, String suffix) {
    final tenths = (BigInt.from(absMinor) * BigInt.from(10) +
            BigInt.from(unitMinor ~/ 2)) ~/
        BigInt.from(unitMinor);
    final whole = tenths ~/ BigInt.from(10);
    final frac = (tenths % BigInt.from(10)).toInt();
    final formatted = frac == 0 ? '$whole' : '$whole.$frac';
    return '$sign$symbol$formatted$suffix';
  }

  if (currencyCode.toUpperCase() == 'INR') {
    if (absMinor >= 10000000 * Money.scale) {
      return formatScaled(10000000 * Money.scale, 'Cr');
    } else if (absMinor >= 100000 * Money.scale) {
      return formatScaled(100000 * Money.scale, 'L');
    } else if (absMinor >= 1000 * Money.scale) {
      return formatScaled(1000 * Money.scale, 'k');
    }
  } else {
    if (absMinor >= 1000000 * Money.scale) {
      return formatScaled(1000000 * Money.scale, 'M');
    } else if (absMinor >= 1000 * Money.scale) {
      return formatScaled(1000 * Money.scale, 'k');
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
