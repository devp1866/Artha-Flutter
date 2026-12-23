import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/tags/models/tag.dart';

void main() {
  group('Expense Model Tests', () {
    test('serializes toInsertMap and deserializes fromMap correctly', () {
      final now = DateTime(2026, 10, 14);
      final tag = Tag(id: 'tag-1', userId: 'user-1', name: 'Coffee', color: '#4F46E5');

      final expense = Expense(
        id: 'exp-123',
        userId: 'user-1',
        categoryId: 'food',
        amount: Money.parse('250.75'),
        date: now,
        note: 'Specialty cold brew',
        importJobId: 'import-1',
        createdAt: now,
        tags: [tag],
      );

      final insertMap = expense.toInsertMap();
      expect(insertMap['user_id'], 'user-1');
      expect(insertMap['category_id'], 'food');
      expect(insertMap['amount'], '250.75');
      expect(insertMap['expense_date'], '2026-10-14');
      expect(insertMap['note'], 'Specialty cold brew');
      expect(insertMap['import_job_id'], 'import-1');
      expect(insertMap['id'], 'exp-123');

      final localMap = expense.toMap();
      expect(localMap['amount_paise'], 25075);
      expect(Expense.fromMap(localMap).amount, Money.parse('250.75'));

      final dbMap = {
        'id': 'exp-123',
        'user_id': 'user-1',
        'category_id': 'food',
        'amount': 250.75,
        'expense_date': '2026-10-14T00:00:00.000',
        'note': 'Specialty cold brew',
        'import_job_id': 'import-1',
        'created_at': '2026-10-14T15:30:00.000',
        'tags': [
          {
            'id': 'tag-1',
            'user_id': 'user-1',
            'name': 'Coffee',
            'color': '#4F46E5',
          }
        ],
      };

      final fromMap = Expense.fromMap(dbMap);
      expect(fromMap.id, 'exp-123');
      expect(fromMap.amount, Money.parse('250.75'));
      expect(fromMap.categoryId, 'food');
      expect(fromMap.tags.length, 1);
      expect(fromMap.tags.first.name, 'Coffee');
    });

    test('copyWith updates properties while retaining others', () {
      final now = DateTime(2026, 10, 14);
      final expense = Expense(
        id: 'exp-1',
        userId: 'user-1',
        categoryId: 'food',
        amount: Money.fromMajor(100),
        date: now,
        createdAt: now,
      );

      final updated = expense.copyWith(
        amount: Money.fromMajor(150),
        note: 'Added tip',
      );

      expect(updated.id, 'exp-1');
      expect(updated.userId, 'user-1');
      expect(updated.amount, Money.fromMajor(150));
      expect(updated.note, 'Added tip');
      expect(updated.categoryId, 'food');
    });
  });
}
