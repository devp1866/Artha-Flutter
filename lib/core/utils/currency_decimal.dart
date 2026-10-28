/// A high-precision decimal representation for financial amounts and currency.
/// Eliminates IEEE-754 binary floating-point drift (e.g., 0.1 + 0.2 != 0.3)
/// by maintaining exact integer-scaled values with internal 4-decimal precision
/// and standard 2-decimal (paise/cents) rounding.
class CurrencyDecimal implements Comparable<CurrencyDecimal> {
  static const int precisionScale = 10000; // 4 decimal places internal precision
  static const int paiseScale = 100;

  final BigInt _scaledValue;

  const CurrencyDecimal._(this._scaledValue);

  static final CurrencyDecimal zero = CurrencyDecimal._(BigInt.zero);
  static final CurrencyDecimal one = CurrencyDecimal._(BigInt.from(10000));

  /// Creates a [CurrencyDecimal] from integer paise/cents (e.g., 15050 paise = ₹150.50).
  factory CurrencyDecimal.fromPaise(int paise) {
    return CurrencyDecimal._(BigInt.from(paise) * BigInt.from(100));
  }

  /// Creates a [CurrencyDecimal] from a [double], rounding to 4 decimal places.
  factory CurrencyDecimal.fromDouble(double value) {
    if (value.isNaN || value.isInfinite) {
      throw ArgumentError('Cannot create CurrencyDecimal from NaN or Infinite');
    }
    final fixedStr = value.toStringAsFixed(4);
    return CurrencyDecimal.parse(fixedStr);
  }

  /// Parses an exact numeric string (e.g., "150", "150.50", "1,500.75")
  /// without introducing binary floating-point inaccuracy.
  static CurrencyDecimal parse(String input) {
    final parsed = tryParse(input);
    if (parsed == null) {
      throw FormatException('Invalid CurrencyDecimal format: "$input"');
    }
    return parsed;
  }

  /// Safe parse that returns `null` on invalid or malformed input.
  static CurrencyDecimal? tryParse(String? input) {
    if (input == null) return null;
    var sanitized = input.trim().replaceAll(',', '');
    if (sanitized.isEmpty) return null;

    bool isNegative = false;
    if (sanitized.startsWith('-')) {
      isNegative = true;
      sanitized = sanitized.substring(1);
    } else if (sanitized.startsWith('+')) {
      sanitized = sanitized.substring(1);
    }

    if (sanitized.isEmpty) return null;

    final parts = sanitized.split('.');
    if (parts.length > 2) return null;

    final wholeStr = parts[0];
    final fracStr = parts.length == 2 ? parts[1] : '';

    if (wholeStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(wholeStr)) {
      return null;
    }
    if (fracStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracStr)) {
      return null;
    }

    final whole = wholeStr.isEmpty ? BigInt.zero : BigInt.parse(wholeStr);

    // Normalize fraction to 4 decimal places
    String paddedFrac = fracStr;
    if (paddedFrac.length > 4) {
      // Round half-up on the 5th digit
      final keep = paddedFrac.substring(0, 4);
      final nextDigit = int.parse(paddedFrac[4]);
      var fracInt = int.parse(keep);
      if (nextDigit >= 5) {
        fracInt += 1;
      }
      paddedFrac = fracInt.toString().padLeft(4, '0');
    } else {
      paddedFrac = paddedFrac.padRight(4, '0');
    }

    final frac = paddedFrac.isEmpty ? BigInt.zero : BigInt.parse(paddedFrac);
    var totalScaled = (whole * BigInt.from(precisionScale)) + frac;
    if (isNegative) {
      totalScaled = -totalScaled;
    }

    return CurrencyDecimal._(totalScaled);
  }

  /// Exact addition
  CurrencyDecimal operator +(CurrencyDecimal other) =>
      CurrencyDecimal._(_scaledValue + other._scaledValue);

  /// Exact subtraction
  CurrencyDecimal operator -(CurrencyDecimal other) =>
      CurrencyDecimal._(_scaledValue - other._scaledValue);

  /// Exact multiplication
  CurrencyDecimal operator *(CurrencyDecimal other) {
    final product = _scaledValue * other._scaledValue;
    final halfScale = BigInt.from(precisionScale ~/ 2);
    // Round half-up
    final rounded = product >= BigInt.zero
        ? (product + halfScale) ~/ BigInt.from(precisionScale)
        : (product - halfScale) ~/ BigInt.from(precisionScale);
    return CurrencyDecimal._(rounded);
  }

  /// Exact division
  CurrencyDecimal operator /(CurrencyDecimal other) {
    if (other._scaledValue == BigInt.zero) {
      throw UnsupportedError('Division by zero in CurrencyDecimal');
    }
    final numerator = _scaledValue * BigInt.from(precisionScale);
    final halfScale = (other._scaledValue.abs()) ~/ BigInt.two;
    final quotient = numerator >= BigInt.zero
        ? (numerator + halfScale) ~/ other._scaledValue
        : (numerator - halfScale) ~/ other._scaledValue;
    return CurrencyDecimal._(quotient);
  }

  CurrencyDecimal operator -() => CurrencyDecimal._(-_scaledValue);

  bool get isNegative => _scaledValue < BigInt.zero;
  bool get isZero => _scaledValue == BigInt.zero;

  @override
  int compareTo(CurrencyDecimal other) =>
      _scaledValue.compareTo(other._scaledValue);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CurrencyDecimal && _scaledValue == other._scaledValue);

  @override
  int get hashCode => _scaledValue.hashCode;

  bool operator <(CurrencyDecimal other) => _scaledValue < other._scaledValue;
  bool operator <=(CurrencyDecimal other) => _scaledValue <= other._scaledValue;
  bool operator >(CurrencyDecimal other) => _scaledValue > other._scaledValue;
  bool operator >=(CurrencyDecimal other) => _scaledValue >= other._scaledValue;

  /// Returns the exact integer paise (cents), rounded to 2 decimal places.
  int toPaise() {
    final paiseVal = _roundHalfUp(_scaledValue, 100);
    return paiseVal.toInt();
  }

  /// Converts to standard [double] (e.g. for chart plotting or UI widgets).
  double toDouble() => _scaledValue.toDouble() / precisionScale;

  /// Returns a string formatted with exactly [fractionDigits] decimal places.
  String toStringAsFixed(int fractionDigits) {
    final isNeg = isNegative;
    final absVal = _scaledValue.abs();
    final divisor = BigInt.from(precisionScale);

    if (fractionDigits == 0) {
      final roundedWhole = _roundHalfUp(absVal, precisionScale);
      return '${isNeg ? '-' : ''}$roundedWhole';
    }

    final scaleFactor = BigInt.from(10).pow(4 - fractionDigits);
    final roundedFrac = (absVal + (scaleFactor ~/ BigInt.two)) ~/ scaleFactor;
    final targetScale = BigInt.from(10).pow(fractionDigits);

    final whole = roundedFrac ~/ targetScale;
    final frac = (roundedFrac % targetScale).toString().padLeft(fractionDigits, '0');

    return '${isNeg ? '-' : ''}$whole.$frac';
  }

  /// Default financial representation (2 decimal places: e.g. "150.50").
  String toAmountString() => toStringAsFixed(2);

  @override
  String toString() => toAmountString();

  static BigInt _roundHalfUp(BigInt value, int divisor) {
    final div = BigInt.from(divisor);
    final half = div ~/ BigInt.two;
    if (value >= BigInt.zero) {
      return (value + half) ~/ div;
    } else {
      return (value - half) ~/ div;
    }
  }
}

