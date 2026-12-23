import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/expenses/models/expense_split.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/expenses/providers/expense_provider.dart';
import 'package:artha/features/history/providers/catch_up_provider.dart';

class FakeAllExpensesNotifier extends AllExpensesNotifier {
  final List<Expense> initialData;
  FakeAllExpensesNotifier(this.initialData);

  @override
  Future<List<Expense>> build() async => initialData;
}

void main() {
  group('SplitParticipant Model Tests', () {
    test('serializes toMap and deserializes fromMap correctly', () {
      const participant = SplitParticipant(
        personId: 'person-123',
        personName: 'Bob',
        amount: Money.fromMinorUnits(3550),
      );

      final map = participant.toMap();
      expect(map['amount_paise'], equals(3550));
      final restored = SplitParticipant.fromMap(map);

      expect(restored.personId, equals('person-123'));
      expect(restored.personName, equals('Bob'));
      expect(restored.amount, equals(Money.parse('35.50')));
    });

    test('copyWith updates fields correctly', () {
      const original = SplitParticipant(
        personId: 'p1',
        personName: 'Alice',
        amount: Money.fromMinorUnits(2000),
      );

      final modified = original.copyWith(
        amount: Money.fromMajor(25),
        personName: 'Alice Smith',
      );
      expect(modified.personId, equals('p1'));
      expect(modified.personName, equals('Alice Smith'));
      expect(modified.amount, equals(Money.fromMajor(25)));
    });
  });

  group('ExpenseSplitData Calculation Tests', () {
    test('initial state produces full share for user with no participants', () {
      final data = ExpenseSplitData.initial(Money.fromMajor(120));
      expect(data.totalBill, equals(Money.fromMajor(120)));
      expect(data.myShare, equals(Money.fromMajor(120)));
      expect(data.participants, isEmpty);
      expect(data.friendsTotal, equals(Money.zero));
      expect(data.isValid, isTrue);
      expect(data.isSplitEnabled, isFalse);
    });

    test('computeEqualSplit splits evenly among user and participants', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.zero),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: Money.zero),
      ];

      // Bill of 90 among 3 people (user + 2 friends) = 30 each
      final result = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(90),
        participants: participants,
      );

      expect(result.myShare, equals(Money.fromMajor(30)));
      expect(result.participants.length, equals(2));
      expect(result.participants[0].amount, equals(Money.fromMajor(30)));
      expect(result.participants[1].amount, equals(Money.fromMajor(30)));
      expect(result.friendsTotal, equals(Money.fromMajor(60)));
      expect(result.isValid, isTrue);
    });

    test('computeEqualSplit handles uneven division with exact paisa precision', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.zero),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: Money.zero),
      ];

      // 100 among 3 people: user gets leftover 33.34, each friend gets 33.33
      final result = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(100),
        participants: participants,
      );

      expect(result.myShare, equals(Money.parse('33.34')));
      expect(result.participants[0].amount, equals(Money.parse('33.33')));
      expect(result.participants[1].amount, equals(Money.parse('33.33')));
      expect(result.friendsTotal, equals(Money.parse('66.66')));
      expect(result.myShare + result.friendsTotal, equals(Money.fromMajor(100)));
      expect(result.isValid, isTrue);

      // 100.01 among 3 people (remainder 2): user 33.34, Alice 33.34, Bob 33.33
      final rem2 = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: Money.parse('100.01'),
        participants: participants,
      );
      expect(rem2.myShare, equals(Money.parse('33.34')));
      expect(rem2.participants[0].amount, equals(Money.parse('33.34')));
      expect(rem2.participants[1].amount, equals(Money.parse('33.33')));
      expect(rem2.myShare + rem2.friendsTotal, equals(Money.parse('100.01')));
      expect(rem2.isValid, isTrue);
    });

    test('rejects split that is off by even 1 paisa (no 0.05 tolerance)', () {
      final offByOnePaisa = ExpenseSplitData(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(100),
        myShare: Money.parse('33.33'),
        participants: const [
          SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.fromMinorUnits(3333)),
          SplitParticipant(personId: 'p2', personName: 'Bob', amount: Money.fromMinorUnits(3333)),
        ],
      );
      expect(offByOnePaisa.isValid, isFalse);

      final negativeParticipant = ExpenseSplitData(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(100),
        myShare: Money.fromMajor(110),
        participants: const [
          SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.fromMinorUnits(-1000)),
        ],
      );
      expect(negativeParticipant.isValid, isFalse);
    });

    test('computeCustomSplit calculates user remaining share accurately', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.fromMinorUnits(4000)),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: Money.fromMinorUnits(2500)),
      ];

      final result = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(100),
        participants: participants,
      );

      expect(result.friendsTotal, equals(Money.fromMajor(65)));
      expect(result.myShare, equals(Money.fromMajor(35)));
      expect(result.isValid, isTrue);
    });

    test('custom split detects when friends total exceeds bill', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: Money.fromMinorUnits(8000)),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: Money.fromMinorUnits(4000)),
      ];

      final result = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: true,
        totalBill: Money.fromMajor(100),
        participants: participants,
      );

      expect(result.friendsTotal, equals(Money.fromMajor(120)));
      expect(result.myShare, equals(Money.fromMajor(-20)));
      expect(result.isValid, isFalse);
    });
  });

  group('Catch-Up Mode Provider Tests', () {
    test('missedDaysCountProvider returns 0 when no expenses exist', () async {
      final container = ProviderContainer(
        overrides: [
          allExpensesProvider.overrideWith(() => FakeAllExpensesNotifier(<Expense>[])),
        ],
      );
      addTearDown(container.dispose);

      // Wait for async notifier to complete
      await container.read(allExpensesProvider.future);
      expect(container.read(missedDaysCountProvider), equals(0));
    });

    test('missedDaysCountProvider detects 3 missed days correctly', () async {
      final now = DateTime.now();
      final threeDaysAgo = now.subtract(const Duration(days: 3));

      final container = ProviderContainer(
        overrides: [
          allExpensesProvider.overrideWith(() => FakeAllExpensesNotifier([
                Expense(
                  id: 'e1',
                  userId: 'u1',
                  categoryId: 'food',
                  amount: Money.fromMajor(25),
                  date: threeDaysAgo,
                  createdAt: threeDaysAgo,
                  tags: const [],
                ),
              ])),
        ],
      );
      addTearDown(container.dispose);

      await container.read(allExpensesProvider.future);
      final missed = container.read(missedDaysCountProvider);
      expect(missed, equals(3));
    });

    test('expensesForDateProvider filters expenses for targeted calendar day', () async {
      final targetDate = DateTime(2026, 10, 14);
      final otherDate = DateTime(2026, 10, 15);

      final exp1 = Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'food',
        amount: Money.fromMajor(15),
        date: DateTime(2026, 10, 14, 10, 30),
        createdAt: DateTime(2026, 10, 14, 10, 30),
        tags: const [],
      );
      final exp2 = Expense(
        id: 'e2',
        userId: 'u1',
        categoryId: 'travel',
        amount: Money.fromMajor(40),
        date: DateTime(2026, 10, 14, 18, 0),
        createdAt: DateTime(2026, 10, 14, 18, 0),
        tags: const [],
      );
      final exp3 = Expense(
        id: 'e3',
        userId: 'u1',
        categoryId: 'shopping',
        amount: Money.fromMajor(80),
        date: otherDate,
        createdAt: otherDate,
        tags: const [],
      );

      final container = ProviderContainer(
        overrides: [
          allExpensesProvider.overrideWith(() => FakeAllExpensesNotifier([exp1, exp2, exp3])),
        ],
      );
      addTearDown(container.dispose);

      await container.read(allExpensesProvider.future);
      final filtered = container.read(expensesForDateProvider(targetDate));
      expect(filtered.length, equals(2));
      expect(filtered.map((e) => e.id), containsAll(['e1', 'e2']));
    });
  });
}
