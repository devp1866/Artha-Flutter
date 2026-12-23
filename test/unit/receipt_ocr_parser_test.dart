import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/services/receipt_ocr_service.dart';
import 'package:artha/core/utils/money.dart';

void main() {
  group('ReceiptOcrParser - Spatial Clustering & Accuracy', () {
    test('aligns split left/right columns by Y coordinate into accurate rows', () {
      const observations = [
        OcrLineObservation(text: 'THIRD WAVE COFFEE', left: 40, top: 20, right: 320, bottom: 48),
        OcrLineObservation(text: '29/11/2026', left: 250, top: 65, right: 380, bottom: 88),
        OcrLineObservation(text: 'Subtotal', left: 20, top: 210, right: 120, bottom: 232),
        OcrLineObservation(text: '400.00', left: 300, top: 212, right: 380, bottom: 234),
        OcrLineObservation(text: 'CGST 2.5%', left: 20, top: 245, right: 130, bottom: 267),
        OcrLineObservation(text: '10.00', left: 310, top: 246, right: 380, bottom: 268),
        OcrLineObservation(text: 'SGST 2.5%', left: 20, top: 280, right: 130, bottom: 302),
        OcrLineObservation(text: '10.00', left: 310, top: 281, right: 380, bottom: 303),
        OcrLineObservation(text: 'GRAND TOTAL', left: 20, top: 325, right: 170, bottom: 355),
        OcrLineObservation(text: '₹ 420.00', left: 285, top: 326, right: 385, bottom: 356),
      ];

      final parsed = ReceiptOcrParser.parseObservations(observations);

      expect(parsed.totalAmount, Money.fromMajor(420));
      expect(parsed.subtotalAmount, Money.fromMajor(400));
      expect(parsed.taxAmount, Money.fromMajor(20));
      expect(parsed.merchantName, 'THIRD WAVE COFFEE');
      expect(parsed.date, DateTime(2026, 11, 29));
      expect(parsed.confidence, ReceiptScanConfidence.high);
    });

    test('ignores phone numbers, GSTIN codes, and discounts when picking bill total', () {
      const receipt = '''
TAX INVOICE
APOLLO PHARMACY
PH: 9876543210
GSTIN: 29AABCA1234F1Z5
Date: 2026-11-18
Crocin 650          120.00
Discount 10%        -12.00
Net Payable       ₹ 108.00
Thank you visit again
''';

      final parsed = ReceiptOcrParser.parseRawText(receipt);

      expect(parsed.totalAmount, Money.fromMajor(108));
      expect(parsed.merchantName, 'APOLLO PHARMACY');
      expect(parsed.date, DateTime(2026, 11, 18));
      expect(parsed.categoryHint, 'health');
    });

    test('parses DD MMM YYYY receipt date and Indian comma-separated amount', () {
      const receipt = '''
RELIANCE SMART BAZAAR
Date: 14 Nov 2026
Items 8 Total Qty 11
Sub Total 2,400.00
GST 120.00
Amount Paid 2,520.00
''';

      final parsed = ReceiptOcrParser.parseRawText(receipt);

      expect(parsed.totalAmount, Money.fromMajor(2520));
      expect(parsed.subtotalAmount, Money.fromMajor(2400));
      expect(parsed.taxAmount, Money.fromMajor(120));
      expect(parsed.date, DateTime(2026, 11, 14));
      expect(parsed.confidence, ReceiptScanConfidence.high);
    });
  });
}
