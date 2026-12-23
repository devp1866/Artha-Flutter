import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_error.dart';
import '../../core/utils/money.dart';
import '../../core/utils/transaction_text_parser.dart';

enum ReceiptScanConfidence { high, medium, low }

/// Immutable bounding-box text line extracted from OCR (decoupled from ML Kit
/// platform objects so spatial row parsing can be unit-tested on the Dart VM).
class OcrLineObservation {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const OcrLineObservation({
    required this.text,
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  double get centerY => (top + bottom) / 2.0;
  double get height => (bottom - top).abs().clamp(1.0, 2000.0);
}

class ParsedReceiptData {
  final Money? totalAmount;
  final List<Money> candidateAmounts;
  final Money? subtotalAmount;
  final Money? taxAmount;
  final String? merchantName;
  final DateTime? date;
  final String? categoryHint;
  final String rawText;
  final ReceiptScanConfidence confidence;

  const ParsedReceiptData({
    required this.totalAmount,
    required this.candidateAmounts,
    this.subtotalAmount,
    this.taxAmount,
    this.merchantName,
    this.date,
    this.categoryHint,
    required this.rawText,
    required this.confidence,
  });

  bool get hasUsableAmount => totalAmount != null && totalAmount!.isPositive;
}

class ReceiptOcrException implements Exception {
  final String message;
  final bool mightNeedInternet;

  const ReceiptOcrException(
    this.message, {
    this.mightNeedInternet = false,
  });

  @override
  String toString() => message;
}

/// Pure deterministic spatial receipt parser. Groups split-column OCR lines by
/// visual Y-row alignment so left-aligned labels ("GRAND TOTAL") pair cleanly
/// with right-aligned currency amounts ("1,245.50").
abstract final class ReceiptOcrParser {
  static final RegExp _amountRegex = RegExp(
    r'(?:(?:₹|rs\.?|inr|\$|usd|€|eur|£|gbp|¥|jpy)\s*)?(\d{1,3}(?:,\d{2,3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _percentRegex = RegExp(r'\d+(?:\.\d+)?\s*%');

  static final List<String> _strongTotalKeywords = [
    'grand total',
    'net payable',
    'amount payable',
    'net amount',
    'total payable',
    'balance due',
    'bill total',
    'invoice total',
    'final total',
    'amount paid',
    'total paid',
    'you paid',
    'card sale',
    'upi paid',
    'total due',
  ];

  static final List<String> _weakTotalKeywords = [
    'total',
    'payable',
    'bill amt',
    'amt due',
  ];

  static final List<String> _nonTotalKeywords = [
    'subtotal',
    'sub total',
    'sub-total',
    'taxable',
    'cgst',
    'sgst',
    'igst',
    'ugst',
    'gst',
    'vat',
    'tax',
    'service charge',
    'discount',
    'savings',
    'saved',
    'round off',
    'roundoff',
    'cash tendered',
    'tendered',
    'change due',
    'balance',
    'mrp',
    'qty',
    'quantity',
    'items',
    'tin',
    'gstin',
    'fssai',
    'invoice no',
    'bill no',
    'order id',
    'receipt no',
    'phone',
    'mob',
    'tel',
    'pin',
    'card no',
    'auth code',
  ];

  static final List<String> _merchantNoisePrefixes = [
    'tax invoice',
    'retail invoice',
    'cash memo',
    'receipt',
    'welcome',
    'thank you',
    'gstin',
    'gst no',
    'cin',
    'fssai',
    'tel',
    'mob',
    'phone',
    'ph:',
    'date',
    'time',
    'bill no',
    'invoice',
    'order',
    'table',
    'cashier',
    'www.',
    'http',
    '***',
    '---',
  ];

  /// Clusters individual bounding-box OCR lines into horizontal visual rows.
  static List<String> clusterIntoVisualRows(List<OcrLineObservation> lines) {
    if (lines.isEmpty) return const [];

    // Estimate median line height to tolerate slight paper skew.
    final heights = lines.map((l) => l.height).toList()..sort();
    final medianHeight = heights[heights.length ~/ 2];
    final yTolerance = (medianHeight * 0.55).clamp(6.0, 28.0);

    final sorted = List<OcrLineObservation>.from(lines)
      ..sort((a, b) {
        final dy = a.centerY - b.centerY;
        if (dy.abs() > yTolerance) return dy.compareTo(0);
        return a.left.compareTo(b.left);
      });

    final rows = <List<OcrLineObservation>>[];
    for (final line in sorted) {
      if (line.text.trim().isEmpty) continue;
      if (rows.isEmpty) {
        rows.add([line]);
        continue;
      }
      final currentRow = rows.last;
      final rowAvgY =
          currentRow.map((l) => l.centerY).reduce((a, b) => a + b) /
              currentRow.length;

      if ((line.centerY - rowAvgY).abs() <= yTolerance) {
        currentRow.add(line);
      } else {
        rows.add([line]);
      }
    }

    return rows.map((row) {
      row.sort((a, b) => a.left.compareTo(b.left));
      return row.map((l) => l.text.trim()).join(' ').trim();
    }).where((s) => s.isNotEmpty).toList();
  }

  /// Parses raw line strings (fallback when no bounding boxes exist).
  static ParsedReceiptData parseRawText(String rawText) {
    final lines = rawText
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parseRows(lines, rawText: rawText);
  }

  /// Parses bounding-box lines for maximum spatial receipt accuracy.
  static ParsedReceiptData parseObservations(
    List<OcrLineObservation> observations, {
    String? rawTextOverride,
  }) {
    final rows = clusterIntoVisualRows(observations);
    return parseRows(
      rows,
      rawText: rawTextOverride ?? rows.join('\n'),
    );
  }

  static ParsedReceiptData parseRows(
    List<String> rows, {
    required String rawText,
  }) {
    if (rows.isEmpty) {
      return ParsedReceiptData(
        totalAmount: null,
        candidateAmounts: const [],
        rawText: rawText,
        confidence: ReceiptScanConfidence.low,
      );
    }

    final scores = <Money, double>{};
    Money? subtotal;
    Money taxSum = Money.zero;

    final totalRowsCount = rows.length;

    for (var i = 0; i < totalRowsCount; i++) {
      final row = rows[i];
      final lower = row.toLowerCase();

      // Skip IDs / phone numbers / addresses lines cleanly
      final isMetadataLine = _isMetadataIdentifierLine(lower);
      final amountsOnRow = _extractRowAmounts(row);

      if (amountsOnRow.isEmpty || isMetadataLine) continue;

      final isStrongTotal = _strongTotalKeywords.any(lower.contains);
      final isWeakTotal = !isStrongTotal && _weakTotalKeywords.any(lower.contains);
      final isSubtotal =
          lower.contains('subtotal') ||
          lower.contains('sub total') ||
          lower.contains('sub-total') ||
          lower.contains('taxable');
      final isTax =
          lower.contains('cgst') ||
          lower.contains('sgst') ||
          lower.contains('igst') ||
          lower.contains('gst') ||
          lower.contains('vat') ||
          lower.contains('tax');
      final hasNonTotalKeyword = _nonTotalKeywords.any(lower.contains);

      // Usually the rightmost currency value on a receipt line is the line total.
      final rightMost = amountsOnRow.last;

      if (isSubtotal && !isStrongTotal) {
        subtotal = rightMost;
      } else if (isTax && !isStrongTotal && !isSubtotal) {
        taxSum += rightMost;
      }

      for (final amt in amountsOnRow) {
        var score = 0.0;

        if (isStrongTotal && amt == rightMost) {
          score += 120.0;
        } else if (isWeakTotal && !isSubtotal && !isTax && amt == rightMost) {
          score += 75.0;
        }

        if (hasNonTotalKeyword && !isStrongTotal) {
          score -= 50.0;
        }

        // Positional weight: totals appear near bottom half of receipts
        final positionRatio = (i + 1) / totalRowsCount;
        if (positionRatio >= 0.5) {
          score += 18.0 * positionRatio;
        }

        // Has explicit decimal currency precision (.00, .50) or currency symbol
        if (row.contains('.') && !amt.isWhole) {
          score += 6.0;
        }
        if (RegExp(r'(?:₹|rs\.?|inr|\$|€|£|¥)', caseSensitive: false)
            .hasMatch(row)) {
          score += 12.0;
        }

        // Slight preference for rightmost value when a line has "2 x 150 = 300"
        if (amt == rightMost) {
          score += 8.0;
        }

        final prevScore = scores[amt];
        scores[amt] =
            prevScore == null || score > prevScore ? score : prevScore;
      }
    }

    // Consistency boost: if subtotal + tax ~= candidate amount, boost that total strongly!
    if (subtotal != null && taxSum.isPositive) {
      final expected = subtotal + taxSum;
      for (final amt in scores.keys.toList()) {
        if ((amt - expected).abs() <= const Money.fromMinorUnits(150)) {
          scores[amt] = scores[amt]! + 65.0;
        }
      }
    }

    final ranked = scores.entries.toList()
      ..sort((a, b) {
        final scoreCmp = b.value.compareTo(a.value);
        if (scoreCmp != 0) return scoreCmp;
        return b.key.compareTo(a.key);
      });

    final bestTotal = ranked.isNotEmpty ? ranked.first.key : null;
    final bestScore = ranked.isNotEmpty ? ranked.first.value : 0.0;

    final candidateAmounts = ranked
        .map((e) => e.key)
        .take(5)
        .toList();

    final merchant = _extractMerchant(rows);
    final date = _extractDate(rows.join(' \n '));

    // Reuse Artha's merchant/category matcher across merchant + top rows
    final hintSource = [
      if (merchant != null) merchant,
      ...rows.take(12),
    ].join(' ');
    final parsedHint = parseTransactionText(hintSource);

    final confidence = bestTotal == null
        ? ReceiptScanConfidence.low
        : bestScore >= 90
            ? ReceiptScanConfidence.high
            : bestScore >= 40
                ? ReceiptScanConfidence.medium
                : ReceiptScanConfidence.low;

    return ParsedReceiptData(
      totalAmount: bestTotal,
      candidateAmounts: candidateAmounts,
      subtotalAmount: subtotal,
      taxAmount: taxSum.isPositive ? taxSum : null,
      merchantName: merchant,
      date: date,
      categoryHint: parsedHint?.categoryHint,
      rawText: rawText,
      confidence: confidence,
    );
  }

  static bool _isMetadataIdentifierLine(String lower) {
    return lower.contains('gstin') ||
        lower.contains('fssai') ||
        lower.contains('cin ') ||
        lower.contains('ph:') ||
        lower.contains('tel:') ||
        lower.contains('mob:') ||
        lower.contains('invoice no') ||
        lower.contains('order id') ||
        lower.contains('txn id') ||
        lower.contains('utr');
  }

  static List<Money> _extractRowAmounts(String row) {
    // Strip dates and percentages so "18%" or "29/11/2026" aren't mistaken for rupee amounts.
    final cleaned = row
        .replaceAll(_percentRegex, ' ')
        .replaceAll(
          RegExp(r'\b\d{1,2}[/\-\.]\d{1,2}[/\-\.]\d{2,4}\b'),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b\d{4}[/\-\.]\d{1,2}[/\-\.]\d{1,2}\b'),
          ' ',
        )
        .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b'), ' ');

    final values = <Money>[];
    for (final m in _amountRegex.allMatches(cleaned)) {
      final rawNum = m.group(1)?.replaceAll(',', '');
      if (rawNum == null) continue;
      // Ignore long integer codes (>= 7 integer digits with no decimal) such as phone/PIN/barcodes
      if (!rawNum.contains('.') && rawNum.length >= 7) continue;
      final parsed = Money.tryParse(rawNum);
      if (parsed != null && parsed.isPositive && parsed <= Money.fromMajor(1000000)) {
        values.add(parsed);
      }
    }
    return values;
  }

  static String? _extractMerchant(List<String> rows) {
    for (final line in rows.take(6)) {
      final trimmed = line.trim();
      final lower = trimmed.toLowerCase();
      if (trimmed.length < 3 || trimmed.length > 48) continue;
      if (_merchantNoisePrefixes.any(lower.startsWith)) continue;
      if (!RegExp(r'[a-zA-Z]{3,}').hasMatch(trimmed)) continue;
      // Reject lines dominated by digits (addresses / phones / dates)
      final digits = RegExp(r'\d').allMatches(trimmed).length;
      if (digits > trimmed.length * 0.4) continue;
      return trimmed;
    }
    return null;
  }

  static DateTime? _extractDate(String text) {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final minDate = DateTime(2020, 1, 1);

    // 1. YYYY-MM-DD
    final isoMatch =
        RegExp(r'\b(20\d{2})[/\-](0?[1-9]|1[0-2])[/\-](0?[1-9]|[12]\d|3[01])\b')
            .firstMatch(text);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final m = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      final dt = _validDateOrNull(y, m, d, minDate, todayEnd);
      if (dt != null) return dt;
    }

    // 2. DD/MM/YYYY or DD-MM-YYYY or DD/MM/YY
    final dmyMatch = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])[/\-\.](0?[1-9]|1[0-2])[/\-\.](\d{2,4})\b',
    ).firstMatch(text);
    if (dmyMatch != null) {
      final d = int.parse(dmyMatch.group(1)!);
      final m = int.parse(dmyMatch.group(2)!);
      var y = int.parse(dmyMatch.group(3)!);
      if (y < 100) y += 2000;
      final dt = _validDateOrNull(y, m, d, minDate, todayEnd);
      if (dt != null) return dt;
    }

    // 3. DD MMM YYYY (e.g. 29 Nov 2026)
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'sept': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final dMonY = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*[\s,\-]+(\d{2,4})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (dMonY != null) {
      final d = int.parse(dMonY.group(1)!);
      final m = months[dMonY.group(2)!.toLowerCase()];
      var y = int.parse(dMonY.group(3)!);
      if (y < 100) y += 2000;
      if (m != null) {
        final dt = _validDateOrNull(y, m, d, minDate, todayEnd);
        if (dt != null) return dt;
      }
    }

    return null;
  }

  static DateTime? _validDateOrNull(
    int year,
    int month,
    int day,
    DateTime minDate,
    DateTime maxDate,
  ) {
    try {
      final dt = DateTime(year, month, day);
      if (dt.year != year || dt.month != month || dt.day != day) return null;
      if (dt.isBefore(minDate) || dt.isAfter(maxDate)) return null;
      return dt;
    } catch (_) {
      return null;
    }
  }
}

/// On-device ML Kit Receipt OCR wrapper. Picks transient camera/gallery
/// images, extracts structured text on-device, and discards temporary photos
/// immediately (zero receipt images saved or uploaded).
class ReceiptOcrService {
  final ImagePicker _picker;

  ReceiptOcrService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  /// Lightweight reachability advisory (used purely to warn offline users
  /// before first-time Play Services ML model initialization, never to block
  /// already-downloaded on-device recognition).
  Future<bool> checkHasInternetAccess() async {
    try {
      final res = await InternetAddress.lookup('clients3.google.com')
          .timeout(const Duration(milliseconds: 1400));
      return res.isNotEmpty && res.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<ParsedReceiptData?> scanFromSource(ImageSource source) async {
    if (kIsWeb) {
      throw const ReceiptOcrException(
        'Receipt camera OCR is only supported on Android & iOS mobile devices.',
      );
    }

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 2200,
        maxHeight: 2200,
        imageQuality: 92,
      );
    } catch (e) {
      final lower = e.toString().toLowerCase();
      if (lower.contains('denied') || lower.contains('permission')) {
        throw const ReceiptOcrException(
          'Camera or photo library access was denied. Enable permission in Settings or enter the expense manually.',
        );
      }
      throw ReceiptOcrException('Unable to open image picker: $e');
    }

    if (picked == null) return null; // User cancelled cleanly

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final recognized = await recognizer.processImage(inputImage);

      final observations = <OcrLineObservation>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          observations.add(
            OcrLineObservation(
              text: line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
            ),
          );
        }
      }

      if (observations.isEmpty && recognized.text.trim().isEmpty) {
        throw const ReceiptOcrException(
          'No readable text detected in that photo. Try brighter lighting, flatten the bill, or enter details manually.',
        );
      }

      return observations.isNotEmpty
          ? ReceiptOcrParser.parseObservations(
              observations,
              rawTextOverride: recognized.text,
            )
          : ReceiptOcrParser.parseRawText(recognized.text);
    } on ReceiptOcrException {
      rethrow;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('model') ||
          msg.contains('download') ||
          msg.contains('waiting for') ||
          msg.contains('play services')) {
        throw const ReceiptOcrException(
          'The on-device text scanner module is still initializing and needs an internet connection once (or Google Play Services update). Connect briefly and retry, or enter manually.',
          mightNeedInternet: true,
        );
      }
      throw const ReceiptOcrException(
        'Receipt scan failed on this photo. You can retry with another photo or enter details manually.',
      );
    } finally {
      await recognizer.close();
      // Discard temporary picked image immediately per no-storage guarantee.
      try {
        final f = File(picked.path);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (e, st) {
        reportNonFatal(e, st, 'receipt_ocr.cleanup_temp_file');
      }
    }
  }
}
