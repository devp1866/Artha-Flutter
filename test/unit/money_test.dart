import 'package:artha/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money exact arithmetic', () {
    test('0.1 + 0.2 equals exactly 0.3 (30 paise)', () {
      final a = Money.parse('0.1');
      final b = Money.parse('0.2');
      final sum = a + b;

      expect(sum.minorUnits, equals(30));
      expect(sum, equals(Money.parse('0.30')));
      expect(sum.toDecimalString(), equals('0.30'));
    });

    test('handles large values up to Postgres NUMERIC(14,2) max exactly', () {
      final maxVal = Money.parse('999999999999.99');
      expect(maxVal.minorUnits, equals(Money.maxPostgresMinorUnits));
      expect(maxVal.toDecimalString(), equals('999999999999.99'));

      final subtracted = maxVal - Money.parse('0.01');
      expect(subtracted.toDecimalString(), equals('999999999999.98'));
      expect(subtracted + const Money.fromMinorUnits(1), equals(maxVal));
    });

    test('handles negative balances cleanly without negative zero', () {
      final owed = Money.parse('150.25');
      final paid = Money.parse('200.00');
      final balance = owed - paid;

      expect(balance.isNegative, isTrue);
      expect(balance.minorUnits, equals(-4975));
      expect(balance.toDecimalString(), equals('-49.75'));
      expect(balance.wholePart, equals(-49));
      expect(balance.fractionalPart, equals(75));
      expect(balance.abs(), equals(Money.parse('49.75')));

      expect(Money.parse('-0.00').minorUnits, equals(0));
      expect(Money.parse('-0.00').isNegative, isFalse);
      expect((-Money.zero).minorUnits, equals(0));
    });

    test('rounds extra fractional digits half-away-from-zero', () {
      expect(Money.parse('1.234').minorUnits, equals(123));
      expect(Money.parse('1.235').minorUnits, equals(124));
      expect(Money.parse('1.999').minorUnits, equals(200));
      expect(Money.parse('-1.235').minorUnits, equals(-124));
      expect(Money.parse('.5').minorUnits, equals(50));
      expect(Money.parse('1,50,000.75').minorUnits, equals(15000075));
    });

    test('splitEqually distributes leftover paise deterministically', () {
      final shares3 = Money.fromMajor(100).splitEqually(3);
      expect(
        shares3.map((m) => m.minorUnits).toList(),
        equals([3334, 3333, 3333]),
      );
      expect(Money.sum(shares3), equals(Money.fromMajor(100)));

      final sharesRem2 = Money.parse('100.01').splitEqually(3);
      expect(
        sharesRem2.map((m) => m.minorUnits).toList(),
        equals([3334, 3334, 3333]),
      );
      expect(Money.sum(sharesRem2), equals(Money.parse('100.01')));

      final negShares = Money.fromMajor(-100).splitEqually(3);
      expect(
        negShares.map((m) => m.minorUnits).toList(),
        equals([-3334, -3333, -3333]),
      );
      expect(Money.sum(negShares), equals(Money.fromMajor(-100)));
    });

    test('multiplyByFraction and divideByInt avoid float drift', () {
      expect(
        Money.parse('100.00').multiplyByFraction(52, 12).toDecimalString(),
        equals('433.33'),
      );
      expect(
        Money.parse('1200.00').divideByInt(12),
        equals(Money.fromMajor(100)),
      );
      expect(
        Money.parse('10.00').multiplyByRatio(0.18),
        equals(Money.parse('1.80')),
      );
    });
  });

  group('Money boundary conversion', () {
    test('fromSupabase treats decimals and whole ints as major currency units', () {
      expect(Money.fromSupabase(100).minorUnits, equals(10000));
      expect(Money.fromSupabase(19.99).minorUnits, equals(1999));
      expect(Money.fromSupabase('19.99').minorUnits, equals(1999));
      expect(Money.fromSupabase('1234.5').minorUnits, equals(123450));
      expect(Money.fromSupabase('0').minorUnits, equals(0));
      expect(Money.fromSupabase(999999999999.99).toDecimalString(), equals('999999999999.99'));
    });

    test('fromMap prefers integer amount_paise and falls back to legacy decimal amount', () {
      expect(
        Money.fromMap({'amount_paise': 1999, 'amount': 5.00}).minorUnits,
        equals(1999),
      );
      expect(
        Money.fromMap({'amount': 19.99}).minorUnits,
        equals(1999),
      );
      expect(
        Money.fromMap({'amount': 100}).minorUnits,
        equals(10000),
      );
      expect(
        Money.fromMap({'amount': '250.75'}).minorUnits,
        equals(25075),
      );
      expect(Money.tryFromMap({}), isNull);
    });

    test('toInputString and toRoundedWholeUnits format cleanly', () {
      expect(Money.parse('150.00').toInputString(), equals('150'));
      expect(Money.parse('150.50').toInputString(), equals('150.50'));
      expect(Money.parse('125.49').toRoundedWholeUnits(), equals(125));
      expect(Money.parse('125.50').toRoundedWholeUnits(), equals(126));
      expect(Money.parse('-125.50').toRoundedWholeUnits(), equals(-126));
    });
  });
}
