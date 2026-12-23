import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/services/backup_service.dart';
import 'package:artha/core/utils/money.dart';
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
    test('toMap produces valid local paise dictionary', () {
      const budget = Budget(
        id: 'budget-101',
        userId: 'user-xyz',
        year: 2026,
        month: 10,
        categoryId: 'groceries',
        amount: Money.fromMinorUnits(45000),
      );

      final map = budget.toMap();
      expect(map['id'], equals('budget-101'));
      expect(map['user_id'], equals('user-xyz'));
      expect(map['year'], equals(2026));
      expect(map['month'], equals(10));
      expect(map['category_id'], equals('groceries'));
      expect(map['amount_paise'], equals(45000));

      final restored = Budget.fromMap(map);
      expect(restored.id, equals(budget.id));
      expect(restored.userId, equals(budget.userId));
      expect(restored.year, equals(budget.year));
      expect(restored.month, equals(budget.month));
      expect(restored.categoryId, equals(budget.categoryId));
      expect(restored.amount, equals(budget.amount));
    });

    test('toInsertMap excludes client id and emits Postgres decimal string', () {
      const budget = Budget(
        id: 'budget-101',
        userId: 'user-xyz',
        year: 2026,
        month: 10,
        categoryId: null,
        amount: Money.fromMinorUnits(250000),
      );

      final insertMap = budget.toInsertMap();
      expect(insertMap.containsKey('id'), isFalse);
      expect(insertMap['user_id'], equals('user-xyz'));
      expect(insertMap['category_id'], isNull);
      expect(insertMap['amount'], equals('2500.00'));
    });
  });

  group('Subscription Model Serialization Tests', () {
    test('toMap serializes subscription entity with integer paise', () {
      final sub = Subscription(
        id: 'sub-1',
        userId: 'user-xyz',
        name: 'Spotify Premium',
        amount: Money.parse('11.99'),
        billingCycle: 'monthly',
        nextRenewalDate: DateTime(2026, 11, 1),
        categoryId: 'entertainment',
        isActive: true,
      );

      final map = sub.toMap();
      expect(map['id'], equals('sub-1'));
      expect(map['user_id'], equals('user-xyz'));
      expect(map['name'], equals('Spotify Premium'));
      expect(map['amount_paise'], equals(1199));
      expect(map['billing_cycle'], equals('monthly'));
      expect(map['is_active'], isTrue);
      expect(sub.toInsertMap()['amount'], equals('11.99'));
    });
  });

  group('Backup Package Format and Integrity Tests', () {
    test('parses legacy v1 backup JSON with decimal and whole-int amounts via BackupService', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(backupServiceProvider);

      final exportDate = DateTime.parse('2026-10-16T18:00:00.000Z');
      final legacyV1Backup = {
        'app': 'Artha',
        'version': 1,
        'exported_at': exportDate.toIso8601String(),
        'user_id': 'usr-777',
        'counts': {
          'expenses': 2,
          'categories': 1,
          'tags': 1,
          'ledger_people': 0,
          'ledger_entries': 1,
          'recurring_expenses': 1,
          'subscriptions': 1,
          'budgets': 1,
        },
        'data': {
          'expenses': [
            {
              'id': 'exp-1',
              'amount': 25.50,
              'category_id': 'dining',
              'expense_date': '2026-10-16T12:00:00.000Z',
              'created_at': '2026-10-16T12:00:00.000Z',
              'user_id': 'usr-777',
            },
            {
              'id': 'exp-2',
              'amount': 100, // whole int in v1 means 100.00, not 100 paise
              'category_id': 'dining',
              'expense_date': '2026-10-16T13:00:00.000Z',
              'created_at': '2026-10-16T13:00:00.000Z',
              'user_id': 'usr-777',
            },
          ],
          'categories': [
            {
              'id': 'cat-1',
              'user_id': 'usr-777',
              'name': 'Special Dining',
              'icon': 'restaurant',
              'color': '4280391411',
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
          'ledger_entries': [
            {
              'id': 'le-1',
              'user_id': 'usr-777',
              'person_id': 'p-1',
              'amount': 450.75,
              'direction': 'gave',
              'entry_date': '2026-10-16',
              'is_settled': false,
              'created_at': '2026-10-16T12:00:00.000Z',
            }
          ],
          'recurring_expenses': [
            {
              'id': 'rec-1',
              'user_id': 'usr-777',
              'name': 'Internet',
              'amount': 999,
              'frequency': 'monthly',
              'next_date': '2026-11-01',
              'is_active': true,
              'created_at': '2026-10-01T00:00:00.000Z',
            }
          ],
          'subscriptions': [
            {
              'id': 'sub-1',
              'user_id': 'usr-777',
              'name': 'Music',
              'amount': 119.0,
              'category_id': 'entertainment',
              'billing_cycle': 'monthly',
              'next_renewal_date': '2026-11-05',
              'is_active': true,
            }
          ],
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

      final parsed = service.parseBackupPackage(json.encode(legacyV1Backup));
      expect(parsed.counts.totalRecords, equals(8));
      expect(parsed.expenses[0].amount.minorUnits, equals(2550));
      expect(parsed.expenses[1].amount.minorUnits, equals(10000));
      expect(parsed.ledgerEntries.first.amount.minorUnits, equals(45075));
      expect(parsed.recurringExpenses.first.amount.minorUnits, equals(99900));
      expect(parsed.subscriptions.first.amount.minorUnits, equals(11900));
      expect(parsed.budgets.first.amount.minorUnits, equals(20000));
    });

    test('parses v2 backup JSON with exact integer amount_paise', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(backupServiceProvider);

      final v2Backup = {
        'app': 'Artha',
        'version': 2,
        'money_unit': 'minor_units',
        'exported_at': '2026-12-23T12:00:00.000Z',
        'user_id': 'usr-777',
        'counts': {
          'expenses': 1,
          'categories': 0,
          'tags': 0,
          'ledger_people': 0,
          'ledger_entries': 0,
          'recurring_expenses': 0,
          'subscriptions': 0,
          'budgets': 1,
        },
        'data': {
          'expenses': [
            {
              'id': 'exp-v2',
              'amount_paise': 99999999999999,
              'category_id': 'dining',
              'expense_date': '2026-12-23T12:00:00.000Z',
              'created_at': '2026-12-23T12:00:00.000Z',
              'user_id': 'usr-777',
            },
          ],
          'categories': [],
          'tags': [],
          'ledger_people': [],
          'ledger_entries': [],
          'recurring_expenses': [],
          'subscriptions': [],
          'budgets': [
            {
              'id': 'b-v2',
              'user_id': 'usr-777',
              'year': 2026,
              'month': 12,
              'category_id': null,
              'amount_paise': 5000000,
            },
          ],
        },
      };

      final parsed = service.parseBackupPackage(json.encode(v2Backup));
      expect(parsed.expenses.first.amount.toDecimalString(), equals('999999999999.99'));
      expect(parsed.budgets.first.amount, equals(Money.fromMajor(50000)));
    });
  });

  group('In-Context Budget Progress Calculation Tests', () {
    test('computes ratio and percentage within budget', () {
      const budgetAmount = Money.fromMinorUnits(100000);
      const spentAmount = Money.fromMinorUnits(65000);

      final ratio = spentAmount.ratioTo(budgetAmount).clamp(0.0, 1.0);
      final isOver = spentAmount > budgetAmount;
      final percent = (spentAmount.ratioTo(budgetAmount) * 100).toInt();

      expect(ratio, closeTo(0.65, 0.001));
      expect(isOver, isFalse);
      expect(percent, equals(65));
    });

    test('handles over-budget scenario with clamp and warning', () {
      const budgetAmount = Money.fromMinorUnits(50000);
      const spentAmount = Money.fromMinorUnits(75000);

      final ratio = spentAmount.ratioTo(budgetAmount).clamp(0.0, 1.0);
      final isOver = spentAmount > budgetAmount;
      final percent = (spentAmount.ratioTo(budgetAmount) * 100).toInt();

      expect(ratio, equals(1.0)); // Clamped for linear progress indicator
      expect(isOver, isTrue);
      expect(percent, equals(150));
    });

    test('detects near-limit threshold (>= 85%) for warning state', () {
      const budgetAmount = Money.fromMinorUnits(10000);
      const spentAmount = Money.fromMinorUnits(8800);

      final ratio = spentAmount.ratioTo(budgetAmount).clamp(0.0, 1.0);
      final isNearLimit = ratio >= 0.85 && spentAmount <= budgetAmount;

      expect(isNearLimit, isTrue);
    });
  });
}
