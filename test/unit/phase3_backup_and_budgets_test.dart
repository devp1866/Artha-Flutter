import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/services/backup_service.dart';
import 'package:artha/features/analytics/models/budget.dart';
import 'package:artha/features/subscriptions/models/subscription.dart';

void main() {
  group('BackupCounts Model Tests', () {
    test('calculates totalRecords accurately across all 8 entity types', () {
      const counts = BackupCounts(
        expenses: 120,
        categories: 8,
        tags: 15,
        ledgerPeople: 4,
        ledgerEntries: 10,
        recurringExpenses: 5,
        subscriptions: 3,
        budgets: 6,
      );

      expect(counts.totalRecords, equals(171));
    });

    test('toMap and fromMap serialize and deserialize cleanly', () {
      const counts = BackupCounts(
        expenses: 50,
        categories: 2,
        tags: 6,
        ledgerPeople: 1,
        ledgerEntries: 2,
        recurringExpenses: 3,
        subscriptions: 4,
        budgets: 5,
      );

      final map = counts.toMap();
      final restored = BackupCounts.fromMap(map);

      expect(restored.expenses, equals(50));
      expect(restored.categories, equals(2));
      expect(restored.tags, equals(6));
      expect(restored.ledgerPeople, equals(1));
      expect(restored.ledgerEntries, equals(2));
      expect(restored.recurringExpenses, equals(3));
      expect(restored.subscriptions, equals(4));
      expect(restored.budgets, equals(5));
      expect(restored.totalRecords, equals(73));
    });

    test('fromMap handles null and missing fields gracefully', () {
      final restored = BackupCounts.fromMap({});
      expect(restored.expenses, equals(0));
      expect(restored.totalRecords, equals(0));
    });
  });

  group('Budget Model Serialization Tests', () {
    test('toMap produces valid database dictionary', () {
      const budget = Budget(
        id: 'budget-101',
        userId: 'user-xyz',
        year: 2026,
        month: 10,
        categoryId: 'groceries',
        amount: 450.0,
      );

      final map = budget.toMap();
      expect(map['id'], equals('budget-101'));
      expect(map['user_id'], equals('user-xyz'));
      expect(map['year'], equals(2026));
      expect(map['month'], equals(10));
      expect(map['category_id'], equals('groceries'));
      expect(map['amount'], equals(450.0));

      final restored = Budget.fromMap(map);
      expect(restored.id, equals(budget.id));
      expect(restored.userId, equals(budget.userId));
      expect(restored.year, equals(budget.year));
      expect(restored.month, equals(budget.month));
      expect(restored.categoryId, equals(budget.categoryId));
      expect(restored.amount, equals(budget.amount));
    });

    test('toInsertMap excludes client id for remote auto-generation', () {
      const budget = Budget(
        id: 'budget-101',
        userId: 'user-xyz',
        year: 2026,
        month: 10,
        categoryId: null,
        amount: 2500.0,
      );

      final insertMap = budget.toInsertMap();
      expect(insertMap.containsKey('id'), isFalse);
      expect(insertMap['user_id'], equals('user-xyz'));
      expect(insertMap['category_id'], isNull);
      expect(insertMap['amount'], equals(2500.0));
    });
  });

  group('Subscription Model Serialization Tests', () {
    test('toMap serializes subscription entity properly', () {
      final sub = Subscription(
        id: 'sub-1',
        userId: 'user-xyz',
        name: 'Spotify Premium',
        amount: 11.99,
        billingCycle: 'monthly',
        nextRenewalDate: DateTime(2026, 11, 1),
        categoryId: 'entertainment',
        isActive: true,
      );

      final map = sub.toMap();
      expect(map['id'], equals('sub-1'));
      expect(map['user_id'], equals('user-xyz'));
      expect(map['name'], equals('Spotify Premium'));
      expect(map['amount'], equals(11.99));
      expect(map['billing_cycle'], equals('monthly'));
      expect(map['is_active'], isTrue);
    });
  });

  group('Backup Package Format and Integrity Tests', () {
    test('full backup JSON round-trip maintains contract and counts', () {
      final exportDate = DateTime.parse('2026-10-16T18:00:00.000Z');
      final sampleBackup = {
        'app': 'Artha',
        'version': 1,
        'exported_at': exportDate.toIso8601String(),
        'user_id': 'usr-777',
        'counts': {
          'expenses': 1,
          'categories': 1,
          'tags': 1,
          'ledger_people': 0,
          'ledger_entries': 0,
          'recurring_expenses': 0,
          'subscriptions': 0,
          'budgets': 1,
        },
        'data': {
          'expenses': [
            {
              'id': 'exp-1',
              'amount': 25.50,
              'category_id': 'dining',
              'date': '2026-10-16T12:00:00.000Z',
              'user_id': 'usr-777',
              'currency': 'INR',
            }
          ],
          'categories': [
            {
              'id': 'cat-1',
              'user_id': 'usr-777',
              'name': 'Special Dining',
              'icon': 'restaurant',
              'color': 4280391411,
              'created_at': '2026-10-01T00:00:00.000Z',
            }
          ],
          'tags': [
            {
              'id': 'tag-1',
              'user_id': 'usr-777',
              'name': 'weekend',
              'created_at': '2026-10-01T00:00:00.000Z',
            }
          ],
          'ledger_people': [],
          'ledger_entries': [],
          'recurring_expenses': [],
          'subscriptions': [],
          'budgets': [
            {
              'id': 'b-1',
              'user_id': 'usr-777',
              'year': 2026,
              'month': 10,
              'category_id': 'dining',
              'amount': 200.0,
            }
          ],
        },
      };

      final jsonStr = json.encode(sampleBackup);
      final decoded = json.decode(jsonStr) as Map<String, dynamic>;

      expect(decoded['app'], equals('Artha'));
      expect(decoded['version'], equals(1));

      final counts = BackupCounts.fromMap(decoded['counts'] as Map<String, dynamic>);
      expect(counts.expenses, equals(1));
      expect(counts.categories, equals(1));
      expect(counts.tags, equals(1));
      expect(counts.budgets, equals(1));
      expect(counts.totalRecords, equals(4));

      final data = decoded['data'] as Map<String, dynamic>;
      expect((data['expenses'] as List).length, equals(1));
      expect((data['budgets'] as List).length, equals(1));
    });
  });

  group('In-Context Budget Progress Calculation Tests', () {
    test('computes ratio and percentage within budget', () {
      const budgetAmount = 1000.0;
      const spentAmount = 650.0;

      final ratio = (spentAmount / budgetAmount).clamp(0.0, 1.0);
      const isOver = spentAmount > budgetAmount;
      final percent = ((spentAmount / budgetAmount) * 100).toInt();

      expect(ratio, closeTo(0.65, 0.001));
      expect(isOver, isFalse);
      expect(percent, equals(65));
    });

    test('handles over-budget scenario with clamp and warning', () {
      const budgetAmount = 500.0;
      const spentAmount = 750.0;

      final ratio = (spentAmount / budgetAmount).clamp(0.0, 1.0);
      const isOver = spentAmount > budgetAmount;
      final percent = ((spentAmount / budgetAmount) * 100).toInt();

      expect(ratio, equals(1.0)); // Clamped for linear progress indicator
      expect(isOver, isTrue);
      expect(percent, equals(150));
    });

    test('detects near-limit threshold (>= 85%) for warning state', () {
      const budgetAmount = 100.0;
      const spentAmount = 88.0;

      final ratio = (spentAmount / budgetAmount).clamp(0.0, 1.0);
      final isNearLimit = ratio >= 0.85 && spentAmount <= budgetAmount;

      expect(isNearLimit, isTrue);
    });
  });
}
