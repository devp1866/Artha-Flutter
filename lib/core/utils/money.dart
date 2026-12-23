/// Exact monetary value backed by integer minor units (paise/cents, scale 100
/// for all currencies).
///
/// In Dart and SQLite, money is always stored and computed as [minorUnits].
/// Postgres remains `NUMERIC(14,2)` — convert exclusively at the data boundary
/// using [Money.fromSupabase], [Money.fromMap], and [toDecimalString].
class Money implements Comparable<Money> {
  /// Fixed minor-unit scale across all currencies (100 paise/cents per unit).
  static const int scale = 100;

  /// Maximum magnitude representable in Postgres `NUMERIC(14,2)` (`999,999,999,999.99`).
  static const int maxPostgresMinorUnits = 99999999999999;

  /// Signed integer minor units (e.g. `15050` = `150.50`, `-2500` = `-25.00`).
  final int minorUnits;

  const Money.fromMinorUnits(this.minorUnits);

  static const Money zero = Money.fromMinorUnits(0);
  static const Money one = Money.fromMinorUnits(scale);

  /// Creates [Money] from whole major units (e.g. `Money.fromMajor(100)` = `100.00`).
  factory Money.fromMajor(int major) => Money.fromMinorUnits(major * scale);

  /// Creates [Money] from a decimal [double] at an untrusted/legacy boundary
  /// (e.g. old JSON backups, OCR numeric conversions, or legacy tests).
  /// Never use [double] for intermediate financial math.
  factory Money.fromDouble(double value) {
    if (value.isNaN || value.isInfinite) {
      throw ArgumentError('Cannot create Money from NaN or Infinite');
    }
    return Money.parse(value.toStringAsFixed(4));
  }

  /// Single boundary converter from Supabase / legacy decimal JSON values
  /// (`String` like `"19.99"` or `num` like `19.99` or `100`, where `100` means
  /// `100.00` — **not** 100 paise).
  factory Money.fromSupabase(Object? value) {
    final parsed = tryFromSupabase(value);
    if (parsed == null) {
      throw FormatException('Invalid Money boundary value: "$value"');
    }
    return parsed;
  }

  /// Safe variant of [Money.fromSupabase], returning `null` if unparseable.
  static Money? tryFromSupabase(Object? value) {
    if (value == null) return null;
    if (value is Money) return value;
    if (value is int) return Money.fromMinorUnits(value * scale);
    if (value is double) {
      if (value.isNaN || value.isInfinite) return null;
      return Money.tryParse(value.toStringAsFixed(4));
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      final direct = tryParse(trimmed);
      if (direct != null) return direct;
      // Handle scientific notation if ever emitted by an external serializer.
      if (trimmed.contains('e') || trimmed.contains('E')) {
        final d = double.tryParse(trimmed);
        if (d != null && d.isFinite) {
          return Money.tryParse(d.toStringAsFixed(4));
        }
      }
      return null;
    }
    return null;
  }

  /// Reads [Money] from a serialized map, preferring exact integer minor units
  /// under [paiseKey] (v2 format) and falling back cleanly to legacy decimal
  /// values under [decimalKey] (v1 backups, old queued mutations, or Supabase rows).
  factory Money.fromMap(
    Map<String, dynamic> map, {
    String paiseKey = 'amount_paise',
    String decimalKey = 'amount',
  }) {
    final parsed = tryFromMap(
      map,
      paiseKey: paiseKey,
      decimalKey: decimalKey,
    );
    if (parsed == null) {
      throw FormatException(
        'Missing or invalid Money field ("$paiseKey" / "$decimalKey")',
      );
    }
    return parsed;
  }

  /// Safe variant of [Money.fromMap], returning `null` when both keys are absent or invalid.
  static Money? tryFromMap(
    Map<String, dynamic> map, {
    String paiseKey = 'amount_paise',
    String decimalKey = 'amount',
  }) {
    if (map.containsKey(paiseKey) && map[paiseKey] != null) {
      final raw = map[paiseKey];
      if (raw is int) return Money.fromMinorUnits(raw);
      if (raw is num && raw.isFinite && raw == raw.truncateToDouble()) {
        return Money.fromMinorUnits(raw.toInt());
      }
      if (raw is String) {
        final parsed = int.tryParse(raw.trim());
        if (parsed != null) return Money.fromMinorUnits(parsed);
      }
      return null;
    }
    if (map.containsKey(decimalKey) && map[decimalKey] != null) {
      return tryFromSupabase(map[decimalKey]);
    }
    return null;
  }

  /// Parses a decimal currency string (e.g. `"150"`, `"150.50"`, `"1,50,000.75"`, `"-12.34"`)
  /// into exact integer minor units without passing through [double].
  /// Extra digits beyond 2 decimal places round half-away-from-zero.
  static Money parse(String input) {
    final parsed = tryParse(input);
    if (parsed == null) {
      throw FormatException('Invalid Money format: "$input"');
    }
    return parsed;
  }

  /// Safe decimal string parser returning `null` on invalid or malformed input.
  static Money? tryParse(String? input) {
    if (input == null) return null;
    var sanitized = input.trim().replaceAll(',', '');
    if (sanitized.isEmpty) return null;

    var isNegative = false;
    if (sanitized.startsWith('-')) {
      isNegative = true;
      sanitized = sanitized.substring(1);
    } else if (sanitized.startsWith('+')) {
      sanitized = sanitized.substring(1);
    }
    if (sanitized.isEmpty || sanitized == '.') return null;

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
    final twoDigitFrac = fracStr.length >= 2
        ? fracStr.substring(0, 2)
        : fracStr.padRight(2, '0');
    var total = whole * BigInt.from(scale) + BigInt.parse(twoDigitFrac);

    if (fracStr.length > 2 && fracStr.codeUnitAt(2) >= 53) {
      // Half-away-from-zero rounding on the 3rd decimal digit ('5' == 53).
      total += BigInt.one;
    }

    if (total == BigInt.zero) return Money.zero;
    final signed = isNegative ? -total : total;
    return Money.fromMinorUnits(signed.toInt());
  }

  bool get isZero => minorUnits == 0;
  bool get isNegative => minorUnits < 0;
  bool get isPositive => minorUnits > 0;
  bool get isWhole => minorUnits.abs() % scale == 0;

  /// Whole major-unit component truncated toward zero (e.g. `-1250` → `-12`).
  int get wholePart => minorUnits ~/ scale;

  /// Non-negative fractional minor units (`0..99`, e.g. `-1250` → `50`).
  int get fractionalPart => minorUnits.abs() % scale;

  Money operator +(Money other) =>
      Money.fromMinorUnits(minorUnits + other.minorUnits);

  Money operator -(Money other) =>
      Money.fromMinorUnits(minorUnits - other.minorUnits);

  Money operator -() =>
      minorUnits == 0 ? Money.zero : Money.fromMinorUnits(-minorUnits);

  Money abs() => isNegative ? -this : this;

  Money multiplyByInt(int factor) => Money.fromMinorUnits(minorUnits * factor);

  /// Multiplies by an exact rational fraction `numerator / denominator`,
  /// rounding half-away-from-zero using [BigInt] to avoid overflow or float drift.
  Money multiplyByFraction(int numerator, int denominator) {
    if (denominator == 0) {
      throw UnsupportedError('Division by zero in Money.multiplyByFraction');
    }
    final numBig = BigInt.from(minorUnits) * BigInt.from(numerator);
    final denBig = BigInt.from(denominator);
    return Money.fromMinorUnits(_roundDivHalfAwayFromZero(numBig, denBig).toInt());
  }

  /// Divides by an integer [divisor], rounding half-away-from-zero.
  Money divideByInt(int divisor) => multiplyByFraction(1, divisor);

  /// Multiplies by a ratio/percentage multiplier (e.g. `1.10` or `0.85`).
  /// Uses exact scaled [BigInt] arithmetic rounded to 6 decimal digits on the ratio.
  Money multiplyByRatio(double ratio) {
    if (ratio.isNaN || ratio.isInfinite) {
      throw ArgumentError('Cannot multiply Money by NaN or Infinite ratio');
    }
    final scaledStr = ratio.toStringAsFixed(6).replaceAll('.', '');
    final numBig = BigInt.from(minorUnits) * BigInt.parse(scaledStr);
    final denBig = BigInt.from(1000000);
    return Money.fromMinorUnits(_roundDivHalfAwayFromZero(numBig, denBig).toInt());
  }

  /// Splits this amount into [ways] shares that ALWAYS sum exactly to `this`.
  /// Any leftover minor units are distributed deterministically (+1 paisa / -1 paisa)
  /// to the earliest indices (`0`, `1`, ..., `remainder - 1`).
  List<Money> splitEqually(int ways) {
    if (ways <= 0) {
      throw ArgumentError.value(ways, 'ways', 'Must be at least 1');
    }
    final sign = isNegative ? -1 : 1;
    final absUnits = minorUnits.abs();
    final base = absUnits ~/ ways;
    final remainder = absUnits % ways;

    return List<Money>.generate(ways, (index) {
      final extra = index < remainder ? 1 : 0;
      return Money.fromMinorUnits(sign * (base + extra));
    });
  }

  /// Exact dimensionless ratio `this / other` (safe for progress bars & percentages).
  double ratioTo(Money other) {
    if (other.isZero) return 0.0;
    return minorUnits / other.minorUnits;
  }

  Money clamp(Money lower, Money upper) {
    if (minorUnits < lower.minorUnits) return lower;
    if (minorUnits > upper.minorUnits) return upper;
    return this;
  }

  static Money min(Money a, Money b) => a.minorUnits <= b.minorUnits ? a : b;
  static Money max(Money a, Money b) => a.minorUnits >= b.minorUnits ? a : b;

  /// Sums an iterable of [Money] values exactly.
  static Money sum(Iterable<Money> values) {
    var total = 0;
    for (final v in values) {
      total += v.minorUnits;
    }
    return Money.fromMinorUnits(total);
  }

  @override
  int compareTo(Money other) => minorUnits.compareTo(other.minorUnits);

  bool operator <(Money other) => minorUnits < other.minorUnits;
  bool operator <=(Money other) => minorUnits <= other.minorUnits;
  bool operator >(Money other) => minorUnits > other.minorUnits;
  bool operator >=(Money other) => minorUnits >= other.minorUnits;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Money && minorUnits == other.minorUnits);

  @override
  int get hashCode => minorUnits.hashCode;

  /// Exact 2-decimal string for Postgres `NUMERIC(14,2)`, CSV exports, and logs
  /// (e.g. `"19.99"`, `"-5.00"`, `"100.00"`).
  String toDecimalString() {
    final absUnits = minorUnits.abs();
    final whole = absUnits ~/ scale;
    final frac = (absUnits % scale).toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}$whole.$frac';
  }

  /// Whole major unit rounded half-away-from-zero (e.g. `125.50` → `126`).
  int toRoundedWholeUnits() {
    return _roundDivHalfAwayFromZero(
      BigInt.from(minorUnits),
      BigInt.from(scale),
    ).toInt();
  }

  /// Compact text for pre-filling input controllers (`"100"` or `"100.50"`).
  String toInputString() {
    if (isWhole) {
      return '${isNegative ? '-' : ''}${minorUnits.abs() ~/ scale}';
    }
    return toDecimalString();
  }

  /// Converts to [double] ONLY for external plotting libraries (`fl_chart`),
  /// native widget bridges, or legacy Edge Function API contracts.
  double toChartDouble() => minorUnits / scale;

  @override
  String toString() => toDecimalString();

  static BigInt _roundDivHalfAwayFromZero(BigInt numerator, BigInt denominator) {
    final isNeg = (numerator.isNegative != denominator.isNegative) &&
        numerator != BigInt.zero;
    final absNum = numerator.abs();
    final absDen = denominator.abs();
    final half = absDen ~/ BigInt.two;
    final rounded = (absNum + half) ~/ absDen;
    return isNeg ? -rounded : rounded;
  }
}
