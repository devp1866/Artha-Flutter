import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/currency_decimal.dart';
import 'package:artha/core/utils/math_evaluator.dart';

void main() {
  group('MathEvaluator Tests', () {
    test('evaluates simple single numbers', () {
      expect(MathEvaluator.evaluate('150'), 150.0);
      expect(MathEvaluator.evaluate('150.50'), 150.50);
      expect(MathEvaluator.evaluate('  99.99  '), 99.99);
      expect(MathEvaluator.evaluate('1,500.50'), 1500.50);
    });

    test('evaluates addition and subtraction without floating point drift', () {
      expect(MathEvaluator.evaluate('150 + 45'), 195.0);
      expect(MathEvaluator.evaluate('200 - 35.5'), 164.5);
      expect(MathEvaluator.evaluate('100 + 50 - 20'), 130.0);
      // Floating point drift tests:
      expect(MathEvaluator.evaluate('0.1 + 0.2'), 0.3);
      expect(MathEvaluator.evaluate('100.10 - 100.00'), 0.1);
      expect(MathEvaluator.evaluate('19.99 + 0.01'), 20.0);
    });

    test('evaluates multiplication and division with unicode symbols', () {
      expect(MathEvaluator.evaluate('50 * 3'), 150.0);
      expect(MathEvaluator.evaluate('50 × 3'), 150.0);
      expect(MathEvaluator.evaluate('300 / 2'), 150.0);
      expect(MathEvaluator.evaluate('300 ÷ 2'), 150.0);
      expect(MathEvaluator.evaluate('0.07 * 100'), 7.0);
    });

    test('respects operator precedence (* and / before + and -)', () {
      expect(MathEvaluator.evaluate('10 + 20 * 2'), 50.0);
      expect(MathEvaluator.evaluate('100 - 40 / 4'), 90.0);
      expect(MathEvaluator.evaluate('10 * 3 + 20 / 2'), 40.0);
    });

    test('handles trailing operators gracefully', () {
      expect(MathEvaluator.evaluate('150 +'), 150.0);
      expect(MathEvaluator.evaluate('200 - '), 200.0);
      expect(MathEvaluator.evaluate('50 ×'), 50.0);
    });

    test('handles division by zero and invalid input safely without crashing', () {
      expect(MathEvaluator.evaluate('100 / 0'), isNull);
      expect(MathEvaluator.evaluate(''), isNull);
      expect(MathEvaluator.evaluate('   '), isNull);
      expect(MathEvaluator.evaluate('abc'), isNull);
      expect(MathEvaluator.evaluate('++--'), isNull);
    });

    test('CurrencyDecimal exact precision operations', () {
      final a = CurrencyDecimal.parse('0.1');
      final b = CurrencyDecimal.parse('0.2');
      final sum = a + b;
      expect(sum.toAmountString(), '0.30');
      expect(sum.toDouble(), 0.3);

      final c = CurrencyDecimal.parse('100.10');
      final d = CurrencyDecimal.parse('100.00');
      expect((c - d).toAmountString(), '0.10');

      final paise = CurrencyDecimal.parse('125.75').toPaise();
      expect(paise, 12575);
    });
  });
}
