import 'currency_decimal.dart';

/// A safe mathematical expression evaluator designed for fintech and expense apps.
/// Evaluates expressions supporting +, -, *, /, ×, ÷ with standard operator precedence
/// using [CurrencyDecimal] to eliminate IEEE-754 binary floating-point drift.
class MathEvaluator {
  MathEvaluator._();

  /// Evaluates [rawExpression] and returns the computed [CurrencyDecimal], or `null` if invalid.
  static CurrencyDecimal? evaluateDecimal(String? rawExpression) {
    if (rawExpression == null) return null;
    var sanitized = rawExpression.trim().replaceAll(',', '');
    if (sanitized.isEmpty) return null;

    // Replace unicode operators with standard ascii
    sanitized = sanitized.replaceAll('×', '*').replaceAll('÷', '/');

    // Strip trailing incomplete operators (e.g. "150 +" -> "150")
    sanitized = sanitized.replaceAll(RegExp(r'[\+\-\*/]+$'), '').trim();
    if (sanitized.isEmpty) return null;

    try {
      final tokens = _tokenize(sanitized);
      if (tokens.isEmpty) return null;
      return _parseExpression(tokens);
    } catch (_) {
      return null;
    }
  }

  /// Evaluates [rawExpression] and returns the computed [double], or `null` if invalid.
  /// Handles commas, symbols, spaces, and incomplete trailing operators gracefully.
  static double? evaluate(String? rawExpression) {
    final decimal = evaluateDecimal(rawExpression);
    return decimal?.toDouble();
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

    for (int i = 0; i < expression.length; i++) {
      final char = expression[i];

      if (char == ' ') {
        continue;
      }

      if (char == '+' || char == '*' || char == '/') {
        flushBuffer();
        tokens.add(char);
      } else if (char == '-') {
        if (buffer.isNotEmpty) {
          flushBuffer();
          tokens.add(char);
        } else {
          final isUnary = tokens.isEmpty ||
              (tokens.last == '+' ||
                  tokens.last == '-' ||
                  tokens.last == '*' ||
                  tokens.last == '/');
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
        // Unexpected character
        return [];
      }
    }

    flushBuffer();
    return tokens;
  }

  static CurrencyDecimal _parseExpression(List<String> tokens) {
    // Two-pass parser: 1st pass for * and /, 2nd pass for + and -
    final intermediateTokens = <dynamic>[];

    int i = 0;
    while (i < tokens.length) {
      final token = tokens[i];
      if (token == '*' || token == '/') {
        if (intermediateTokens.isEmpty || i + 1 >= tokens.length) {
          throw const FormatException('Malformed expression');
        }
        final prevVal = intermediateTokens.removeLast() as CurrencyDecimal;
        final nextVal = CurrencyDecimal.parse(tokens[i + 1]);
        if (token == '/') {
          if (nextVal.isZero) throw UnsupportedError('Division by zero');
          intermediateTokens.add(prevVal / nextVal);
        } else {
          intermediateTokens.add(prevVal * nextVal);
        }
        i += 2;
      } else if (token == '+' || token == '-') {
        intermediateTokens.add(token);
        i++;
      } else {
        intermediateTokens.add(CurrencyDecimal.parse(token));
        i++;
      }
    }

    if (intermediateTokens.isEmpty) {
      throw const FormatException('Empty tokens');
    }

    CurrencyDecimal result = intermediateTokens[0] as CurrencyDecimal;
    int j = 1;
    while (j < intermediateTokens.length) {
      final op = intermediateTokens[j] as String;
      final nextVal = intermediateTokens[j + 1] as CurrencyDecimal;
      if (op == '+') {
        result = result + nextVal;
      } else if (op == '-') {
        result = result - nextVal;
      }
      j += 2;
    }

    return result;
  }
}
