import 'package:flutter_test/flutter_test.dart';
import 'package:artha/features/expenses/models/expense_preset.dart';
import 'package:artha/features/settings/models/upcoming_bill.dart';

void main() {
  group('ExpensePreset Model Tests', () {
    test('serializes toMap and deserializes fromMap correctly', () {
      const preset = ExpensePreset(
        id: 'preset-1',
        title: 'Morning Coffee',
        amount: 3.50,
        categoryId: 'food',
        tags: ['beverage', 'morning'],
        isCustom: true,
        usageCount: 12,
      );

      final map = preset.toMap();
      final restored = ExpensePreset.fromMap(map);

      expect(restored.id, equals('preset-1'));
      expect(restored.title, equals('Morning Coffee'));
      expect(restored.amount, equals(3.50));
      expect(restored.categoryId, equals('food'));
      expect(restored.tags, equals(['beverage', 'morning']));
      expect(restored.isCustom, isTrue);
      expect(restored.usageCount, equals(12));
    });

    test('copyWith updates fields correctly', () {
      const original = ExpensePreset(
        id: 'preset-1',
        title: 'Coffee',
        amount: 3.0,
        categoryId: 'food',
      );

      final updated = original.copyWith(
        amount: 4.5,
        title: 'Specialty Coffee',
        isCustom: true,
      );

      expect(updated.id, equals('preset-1'));
      expect(updated.title, equals('Specialty Coffee'));
      expect(updated.amount, equals(4.5));
      expect(updated.isCustom, isTrue);
      expect(updated.categoryId, equals('food'));
    });
  });

  group('UpcomingBill Model & Calculation Tests', () {
    test('calculates isDueToday correctly', () {
      final now = DateTime.now();
      final todayBill = UpcomingBill(
        id: 'bill-1',
        name: 'Internet Fiber',
        amount: 60.0,
        dueDate: now,
        isSubscription: true,
      );

      expect(todayBill.isDueToday, isTrue);
      expect(todayBill.isOverdue, isFalse);
      expect(todayBill.daysUntilDue, equals(0));
    });

    test('calculates daysUntilDue and isOverdue for future and past bills', () {
      final now = DateTime.now();
      final tomorrow = now.add(const Duration(days: 1));
      final futureBill = UpcomingBill(
        id: 'bill-2',
        name: 'Netflix',
        amount: 15.99,
        dueDate: tomorrow,
        isSubscription: true,
      );

      expect(futureBill.isDueToday, isFalse);
      expect(futureBill.isOverdue, isFalse);
      expect(futureBill.daysUntilDue, equals(1));

      final pastDate = now.subtract(const Duration(days: 2));
      final overdueBill = UpcomingBill(
        id: 'bill-3',
        name: 'Electric Bill',
        amount: 110.0,
        dueDate: pastDate,
        isSubscription: false,
      );

      expect(overdueBill.isOverdue, isTrue);
      expect(overdueBill.isDueToday, isFalse);
      expect(overdueBill.daysUntilDue, lessThan(0));
    });
  });
}
