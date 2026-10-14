import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/currency_formatter.dart';

void main() {
  group('Currency Formatter Tests', () {
    test('formats standard USD correctly', () {
      final formatted = formatCurrency(1250.50, 'USD');
      expect(formatted.contains('\$'), isTrue);
      expect(formatted.contains('1,250.50'), isTrue);
    });

    test('formats INR with Indian numbering system grouping (lakhs)', () {
      final formatted = formatCurrency(150000.0, 'INR');
      expect(formatted.contains('₹'), isTrue);
      // In en_IN locale, 150000 is grouped as 1,50,000.00
      expect(formatted.contains('1,50,000'), isTrue);
    });

    test('formats compact currency for INR (thousands, lakhs, crores)', () {
      expect(formatCompactCurrency(4500, 'INR'), '₹4.5k');
      expect(formatCompactCurrency(5000, 'INR'), '₹5k');
      expect(formatCompactCurrency(150000, 'INR'), '₹1.5L');
      expect(formatCompactCurrency(200000, 'INR'), '₹2L');
      expect(formatCompactCurrency(25000000, 'INR'), '₹2.5Cr');
      expect(formatCompactCurrency(10000000, 'INR'), '₹1Cr');
    });

    test('formats compact currency for international currencies (K, M)', () {
      expect(formatCompactCurrency(4500, 'USD'), '\$4.5k');
      expect(formatCompactCurrency(1500000, 'USD'), '\$1.5M');
      expect(formatCompactCurrency(2000000, 'EUR'), '€2M');
    });

    test('masks currency when isMasked is true (Privacy Mode)', () {
      expect(formatCurrency(150000.0, 'INR', isMasked: true), '₹••••••');
      expect(formatCurrency(50.0, 'USD', isMasked: true), '\$••••••');
      expect(formatCompactCurrency(150000.0, 'INR', isMasked: true), '₹••••');
    });

    test('retrieves correct currency symbols', () {
      expect(getCurrencySymbol('INR'), '₹');
      expect(getCurrencySymbol('USD'), '\$');
      expect(getCurrencySymbol('EUR'), '€');
      expect(getCurrencySymbol('GBP'), '£');
      expect(getCurrencySymbol('JPY'), '¥');
    });
  });
}
