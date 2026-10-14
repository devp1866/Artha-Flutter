import 'package:intl/intl.dart';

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
