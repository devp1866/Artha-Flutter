import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/math_evaluator.dart';
import 'package:artha/core/utils/money.dart';

void main() {
  group('MathEvaluator Tests', () {
    test('evaluates simple single numbers', () {
      expect(MathEvaluator.evaluateMoney('150'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('150.50'), Money.parse('150.50'));
      expect(MathEvaluator.evaluateMoney('  99.99  '), Money.parse('99.99'));
      expect(MathEvaluator.evaluateMoney('1,500.50'), Money.parse('1500.50'));
    });

    test('evaluates addition and subtraction without floating point drift', () {
      expect(MathEvaluator.evaluateMoney('150 + 45'), Money.fromMajor(195));
      expect(MathEvaluator.evaluateMoney('200 - 35.5'), Money.parse('164.50'));
      expect(MathEvaluator.evaluateMoney('100 + 50 - 20'), Money.fromMajor(130));
      // Floating point drift tests:
      expect(MathEvaluator.evaluateMoney('0.1 + 0.2'), Money.parse('0.30'));
      expect(MathEvaluator.evaluateMoney('100.10 - 100.00'), Money.parse('0.10'));
      expect(MathEvaluator.evaluateMoney('19.99 + 0.01'), Money.fromMajor(20));
    });

    test('evaluates multiplication and division with unicode symbols', () {
      expect(MathEvaluator.evaluateMoney('50 * 3'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('50 × 3'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('300 / 2'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('300 ÷ 2'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('0.07 * 100'), Money.fromMajor(7));
    });

    test('respects operator precedence (* and / before + and -)', () {
      expect(MathEvaluator.evaluateMoney('10 + 20 * 2'), Money.fromMajor(50));
      expect(MathEvaluator.evaluateMoney('100 - 40 / 4'), Money.fromMajor(90));
      expect(MathEvaluator.evaluateMoney('10 * 3 + 20 / 2'), Money.fromMajor(40));
    });

    test('handles trailing operators gracefully', () {
      expect(MathEvaluator.evaluateMoney('150 +'), Money.fromMajor(150));
      expect(MathEvaluator.evaluateMoney('200 - '), Money.fromMajor(200));
      expect(MathEvaluator.evaluateMoney('50 ×'), Money.fromMajor(50));
    });

    test('handles division by zero and invalid input safely without crashing', () {
      expect(MathEvaluator.evaluateMoney('100 / 0'), isNull);
      expect(MathEvaluator.evaluateMoney(''), isNull);
      expect(MathEvaluator.evaluateMoney('   '), isNull);
      expect(MathEvaluator.evaluateMoney('abc'), isNull);
      expect(MathEvaluator.evaluateMoney('++--'), isNull);
    });

    test('Money exact precision operations replace CurrencyDecimal', () {
      final a = Money.parse('0.1');
      final b = Money.parse('0.2');
      final sum = a + b;
      expect(sum.toDecimalString(), '0.30');
      expect(sum.minorUnits, 30);

      final c = Money.parse('100.10');
      final d = Money.parse('100.00');
      expect((c - d).toDecimalString(), '0.10');

      final paise = Money.parse('125.75').minorUnits;
      expect(paise, 12575);
    });
  });
}
