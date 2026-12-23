import 'money.dart';

/// Exact fixed-point arithmetic used internally during multi-step expression
/// evaluation so intermediate operations (`*`, `/`) keep 4 decimal places
/// before rounding once to integer minor units ([Money]).
class _ExprDecimal {
  static const int _scale = 10000;
  static final BigInt _scaleBig = BigInt.from(_scale);
  static final BigInt _halfScale = BigInt.from(_scale ~/ 2);
  static final BigInt _paiseFactor = BigInt.from(100);

  final BigInt _scaled;
  const _ExprDecimal._(this._scaled);

  static _ExprDecimal parse(String raw) {
    var sanitized = raw.trim().replaceAll(',', '');
    if (sanitized.isEmpty) throw const FormatException('Empty expression token');

    var isNegative = false;
    if (sanitized.startsWith('-')) {
      isNegative = true;
      sanitized = sanitized.substring(1);
    } else if (sanitized.startsWith('+')) {
      sanitized = sanitized.substring(1);
    }
    if (sanitized.isEmpty || sanitized == '.') {
      throw FormatException('Invalid numeric token: "$raw"');
    }

    final parts = sanitized.split('.');
    if (parts.length > 2) {
      throw FormatException('Invalid numeric token: "$raw"');
    }
    final wholeStr = parts[0];
    final fracStr = parts.length == 2 ? parts[1] : '';
    if (wholeStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(wholeStr)) {
      throw FormatException('Invalid numeric token: "$raw"');
    }
    if (fracStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracStr)) {
      throw FormatException('Invalid numeric token: "$raw"');
    }

    final whole = wholeStr.isEmpty ? BigInt.zero : BigInt.parse(wholeStr);
    final paddedFrac = fracStr.length >= 4
        ? fracStr.substring(0, 4)
        : fracStr.padRight(4, '0');
    var total = whole * _scaleBig + BigInt.parse(paddedFrac);
    if (fracStr.length > 4 && fracStr.codeUnitAt(4) >= 53) {
      total += BigInt.one;
    }
    return _ExprDecimal._(isNegative ? -total : total);
  }

  bool get isZero => _scaled == BigInt.zero;

  _ExprDecimal operator +(_ExprDecimal other) =>
      _ExprDecimal._(_scaled + other._scaled);

  _ExprDecimal operator -(_ExprDecimal other) =>
      _ExprDecimal._(_scaled - other._scaled);

  _ExprDecimal operator *(_ExprDecimal other) {
    final product = _scaled * other._scaled;
    final rounded = product >= BigInt.zero
        ? (product + _halfScale) ~/ _scaleBig
        : (product - _halfScale) ~/ _scaleBig;
    return _ExprDecimal._(rounded);
  }

  _ExprDecimal operator /(_ExprDecimal other) {
    if (other.isZero) throw UnsupportedError('Division by zero');
    final numerator = _scaled * _scaleBig;
    final half = other._scaled.abs() ~/ BigInt.two;
    final isNeg = (numerator.isNegative != other._scaled.isNegative) &&
        numerator != BigInt.zero;
    final absQ = (numerator.abs() + half) ~/ other._scaled.abs();
    return _ExprDecimal._(isNeg ? -absQ : absQ);
  }

  Money toMoney() {
    final isNeg = _scaled.isNegative;
    final absVal = _scaled.abs();
    final half = _paiseFactor ~/ BigInt.two;
    final minor = (absVal + half) ~/ _paiseFactor;
    if (minor == BigInt.zero) return Money.zero;
    return Money.fromMinorUnits((isNeg ? -minor : minor).toInt());
  }
}

/// Safe mathematical expression evaluator for the fintech calculator keypad.
/// Supports `+`, `-`, `*`, `/`, `×`, `÷` with standard operator precedence and
/// exact fixed-point intermediate arithmetic returning [Money].
class MathEvaluator {
  MathEvaluator._();

  /// Evaluates [rawExpression] and returns exact integer-backed [Money], or `null` if invalid.
  /// Handles commas, spaces, unicode operators, and trailing incomplete operators gracefully.
  static Money? evaluateMoney(String? rawExpression) {
    if (rawExpression == null) return null;
    var sanitized = rawExpression.trim().replaceAll(',', '');
    if (sanitized.isEmpty) return null;

    sanitized = sanitized.replaceAll('×', '*').replaceAll('÷', '/');
    sanitized = sanitized.replaceAll(RegExp(r'[\+\-\*/]+$'), '').trim();
    if (sanitized.isEmpty) return null;

    try {
      final tokens = _tokenize(sanitized);
      if (tokens.isEmpty) return null;
      return _parseExpression(tokens).toMoney();
    } catch (_) {
      return null;
    }
  }

  static List<String> _tokenize(String expression) {
    final tokens = <String>[];
    final buffer = StringBuffer();

    void flushBuffer() {
      if (buffer.isNotEmpty) {
        tokens.add(buffer.toString());
        buffer.clear();
      }
    }

    for (var i = 0; i < expression.length; i++) {
      final char = expression[i];
      if (char == ' ') continue;

      if (char == '+' || char == '*' || char == '/') {
        flushBuffer();
        tokens.add(char);
      } else if (char == '-') {
        if (buffer.isNotEmpty) {
          flushBuffer();
          tokens.add(char);
        } else {
          final isUnary = tokens.isEmpty ||
              tokens.last == '+' ||
              tokens.last == '-' ||
              tokens.last == '*' ||
              tokens.last == '/';
          if (isUnary) {
            buffer.write(char);
          } else {
            tokens.add(char);
          }
        }
      } else if ((char.codeUnitAt(0) >= 48 && char.codeUnitAt(0) <= 57) ||
          char == '.') {
        buffer.write(char);
      } else {
        return [];
      }
    }

    flushBuffer();
    return tokens;
  }

  static _ExprDecimal _parseExpression(List<String> tokens) {
    final intermediate = <Object>[];
    var i = 0;
    while (i < tokens.length) {
      final token = tokens[i];
      if (token == '*' || token == '/') {
        if (intermediate.isEmpty || i + 1 >= tokens.length) {
          throw const FormatException('Malformed expression');
        }
        final prev = intermediate.removeLast() as _ExprDecimal;
        final next = _ExprDecimal.parse(tokens[i + 1]);
        intermediate.add(token == '/' ? prev / next : prev * next);
        i += 2;
      } else if (token == '+' || token == '-') {
        intermediate.add(token);
        i++;
      } else {
        intermediate.add(_ExprDecimal.parse(token));
        i++;
      }
    }

    if (intermediate.isEmpty) {
      throw const FormatException('Empty expression');
    }

    var result = intermediate[0] as _ExprDecimal;
    var j = 1;
    while (j < intermediate.length) {
      final op = intermediate[j] as String;
      final next = intermediate[j + 1] as _ExprDecimal;
      result = op == '+' ? result + next : result - next;
      j += 2;
    }
    return result;
  }
}
