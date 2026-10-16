import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
        amount: 35.50,
      );

      final map = participant.toMap();
      final restored = SplitParticipant.fromMap(map);

      expect(restored.personId, equals('person-123'));
      expect(restored.personName, equals('Bob'));
      expect(restored.amount, equals(35.50));
    });

    test('copyWith updates fields correctly', () {
      const original = SplitParticipant(
        personId: 'p1',
        personName: 'Alice',
        amount: 20.0,
      );

      final modified = original.copyWith(amount: 25.0, personName: 'Alice Smith');
      expect(modified.personId, equals('p1'));
      expect(modified.personName, equals('Alice Smith'));
      expect(modified.amount, equals(25.0));
    });
  });

  group('ExpenseSplitData Calculation Tests', () {
    test('initial state produces full share for user with no participants', () {
      final data = ExpenseSplitData.initial(120.0);
      expect(data.totalBill, equals(120.0));
      expect(data.myShare, equals(120.0));
      expect(data.participants, isEmpty);
      expect(data.friendsTotal, equals(0.0));
      expect(data.isValid, isTrue);
      expect(data.isSplitEnabled, isFalse);
    });

    test('computeEqualSplit splits evenly among user and participants', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: 0),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: 0),
      ];

      // Bill of $90 among 3 people (user + 2 friends) = $30 each
      final result = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: 90.0,
        participants: participants,
      );

      expect(result.myShare, equals(30.0));
      expect(result.participants.length, equals(2));
      expect(result.participants[0].amount, equals(30.0));
      expect(result.participants[1].amount, equals(30.0));
      expect(result.friendsTotal, equals(60.0));
      expect(result.isValid, isTrue);
    });

    test('computeEqualSplit handles uneven division with exact cent precision', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: 0),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: 0),
      ];

      // $100 among 3 people: each friend gets 33.33, user gets remaining 33.34
      final result = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: 100.0,
        participants: participants,
      );

      expect(result.participants[0].amount, equals(33.33));
      expect(result.participants[1].amount, equals(33.33));
      expect(result.friendsTotal, equals(66.66));
      expect(result.myShare, equals(33.34));
      expect(result.myShare + result.friendsTotal, equals(100.0));
      expect(result.isValid, isTrue);
    });

    test('computeCustomSplit calculates user remaining share accurately', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: 40.0),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: 25.0),
      ];

      final result = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: true,
        totalBill: 100.0,
        participants: participants,
      );

      expect(result.friendsTotal, equals(65.0));
      expect(result.myShare, equals(35.0));
      expect(result.isValid, isTrue);
    });

    test('custom split detects when friends total exceeds bill', () {
      final participants = [
        const SplitParticipant(personId: 'p1', personName: 'Alice', amount: 80.0),
        const SplitParticipant(personId: 'p2', personName: 'Bob', amount: 40.0),
      ];

      final result = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: true,
        totalBill: 100.0,
        participants: participants,
      );

      expect(result.friendsTotal, equals(120.0));
      expect(result.myShare, equals(-20.0));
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
                  amount: 25.0,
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
        amount: 15.0,
        date: DateTime(2026, 10, 14, 10, 30),
        createdAt: DateTime(2026, 10, 14, 10, 30),
        tags: const [],
      );
      final exp2 = Expense(
        id: 'e2',
        userId: 'u1',
        categoryId: 'travel',
        amount: 40.0,
        date: DateTime(2026, 10, 14, 18, 0),
        createdAt: DateTime(2026, 10, 14, 18, 0),
        tags: const [],
      );
      final exp3 = Expense(
        id: 'e3',
        userId: 'u1',
        categoryId: 'shopping',
        amount: 80.0,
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
