import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/math_evaluator.dart';

void main() {
  group('MathEvaluator Tests', () {
    test('evaluates simple single numbers', () {
      expect(MathEvaluator.evaluate('150'), 150.0);
      expect(MathEvaluator.evaluate('150.50'), 150.50);
      expect(MathEvaluator.evaluate('  99.99  '), 99.99);
      expect(MathEvaluator.evaluate('1,500.50'), 1500.50);
    });

    test('evaluates addition and subtraction', () {
      expect(MathEvaluator.evaluate('150 + 45'), 195.0);
      expect(MathEvaluator.evaluate('200 - 35.5'), 164.5);
      expect(MathEvaluator.evaluate('100 + 50 - 20'), 130.0);
    });

    test('evaluates multiplication and division with unicode symbols', () {
      expect(MathEvaluator.evaluate('50 * 3'), 150.0);
      expect(MathEvaluator.evaluate('50 × 3'), 150.0);
      expect(MathEvaluator.evaluate('300 / 2'), 150.0);
      expect(MathEvaluator.evaluate('300 ÷ 2'), 150.0);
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
  });
}
