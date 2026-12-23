import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/database/artha_local_db.dart';
import '../../core/utils/money.dart';
import '../accounts/models/account.dart';
import '../expenses/models/expense.dart';
import '../incomes/models/income.dart';
import '../ledger/models/ledger_entry.dart';
import '../ledger/models/ledger_person.dart';
import '../settings/models/recurring_expense.dart';
import '../subscriptions/models/subscription.dart';

const String demoUserId = 'demo-local-user';
const String demoDbFileName = 'artha_demo.db';

/// `true` while the app is running in offline isolated Demo Mode.
/// Real Supabase sync, AI calls, notifications, and home widgets must check
/// this flag and remain completely disabled.
final demoModeActiveProvider = StateProvider<bool>((ref) => false);

/// Holds the active isolated `artha_demo.db` instance when Demo Mode is on.
final demoLocalDbProvider = StateProvider<ArthaLocalDb?>((ref) => null);

/// Manages entering and exiting isolated Demo Mode using a dedicated SQLite
/// file (`artha_demo.db`) so sample data can never mix with real accounts.
class DemoModeManager {
  static Future<String> resolveDemoDbPath({String? directoryOverride}) async {
    final baseDir = directoryOverride ?? await getDatabasesPath();
    return p.join(baseDir, demoDbFileName);
  }

  static Future<ArthaLocalDb> openAndSeed({
    String? pathOverride,
    DatabaseFactory? factory,
    DateTime? nowOverride,
  }) async {
    final dbPath = pathOverride ??
        (factory != null ? inMemoryDatabasePath : await resolveDemoDbPath());
    final db = await ArthaLocalDb.open(
      pathOverride: dbPath,
      factory: factory,
    );
    await seedSampleData(db, now: nowOverride ?? DateTime.now());
    return db;
  }

  /// Deletes all demo records, closes [db], and removes the SQLite file from disk.
  static Future<void> wipeAndClose(
    ArthaLocalDb? db, {
    String? pathOverride,
  }) async {
    if (db != null) {
      await db.clearUserData(demoUserId);
      await db.close();
    }
    final targetPath = pathOverride ?? await resolveDemoDbPath();
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$targetPath$suffix');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  /// Seeds 3 months of realistic sample financial data strictly under
  /// [demoUserId].
  static Future<void> seedSampleData(
    ArthaLocalDb db, {
    required DateTime now,
  }) async {
    final existing = await db.getAccounts(demoUserId);
    if (existing.isNotEmpty) return;

    final cash = Account(
      id: 'demo-acc-cash',
      userId: demoUserId,
      name: 'Cash',
      type: AccountType.cash,
      createdAt: now.subtract(const Duration(days: 90)),
    );
    final upi = Account(
      id: 'demo-acc-upi',
      userId: demoUserId,
      name: 'UPI',
      type: AccountType.upi,
      createdAt: now.subtract(const Duration(days: 90)),
    );
    final bank = Account(
      id: 'demo-acc-bank',
      userId: demoUserId,
      name: 'Bank',
      type: AccountType.bank,
      createdAt: now.subtract(const Duration(days: 90)),
    );
    final card = Account(
      id: 'demo-acc-card',
      userId: demoUserId,
      name: 'Rewards Card',
      type: AccountType.card,
      createdAt: now.subtract(const Duration(days: 90)),
    );
    await db.replaceAccounts(demoUserId, [cash, upi, bank, card]);

    final incomes = <Income>[];
    final expenses = <Expense>[];
    var expIdx = 1;

    for (var offset = 0; offset < 3; offset++) {
      final monthDate = DateTime(now.year, now.month - offset, 1);
      incomes.add(
        Income(
          id: 'demo-inc-sal-$offset',
          userId: demoUserId,
          amount: const Money.fromMinorUnits(7500000),
          source: 'Salary',
          accountId: bank.id,
          date: DateTime(monthDate.year, monthDate.month, 1),
          note: 'Monthly sample salary',
          createdAt: DateTime(monthDate.year, monthDate.month, 1, 9),
        ),
      );
      if (offset == 1) {
        incomes.add(
          Income(
            id: 'demo-inc-free-$offset',
            userId: demoUserId,
            amount: const Money.fromMinorUnits(1200000),
            source: 'Freelance Design',
            accountId: upi.id,
            date: DateTime(monthDate.year, monthDate.month, 14),
            createdAt: DateTime(monthDate.year, monthDate.month, 14, 15),
          ),
        );
      }

      final monthSamples = [
        ('food', 48500, 'Swiggy Dinner', upi.id, 3),
        ('groceries', 245000, 'Fresh Mart Groceries', card.id, 5),
        ('transport', 32000, 'Metro Card Top-up', upi.id, 8),
        ('bills', 180000, 'Broadband & Mobile', bank.id, 10),
        ('entertainment', 64900, 'Streaming Bundle', card.id, 12),
        ('health', 95000, 'Pharmacy', cash.id, 16),
      ];
      for (final s in monthSamples) {
        final maxDay = DateTime(monthDate.year, monthDate.month + 1, 0).day;
        final safeDay = s.$5 > maxDay ? maxDay : s.$5;
        final d = DateTime(monthDate.year, monthDate.month, safeDay);
        expenses.add(
          Expense(
            id: 'demo-exp-${expIdx++}',
            userId: demoUserId,
            categoryId: s.$1,
            amount: Money.fromMinorUnits(s.$2),
            date: d,
            note: s.$3,
            accountId: s.$4,
            createdAt: d,
          ),
        );
      }
    }

    await db.replaceAllIncomes(demoUserId, incomes);
    await db.replaceAllExpenses(demoUserId, expenses);

    final aarav = LedgerPerson(
      id: 'demo-person-1',
      userId: demoUserId,
      name: 'Aarav Mehta',
      createdAt: now.subtract(const Duration(days: 40)),
    );
    final priya = LedgerPerson(
      id: 'demo-person-2',
      userId: demoUserId,
      name: 'Priya Shah',
      createdAt: now.subtract(const Duration(days: 20)),
    );
    await db.replaceLedgerPeople(demoUserId, [aarav, priya]);
    await db.replaceLedgerEntries(demoUserId, [
      LedgerEntry(
        id: 'demo-le-1',
        userId: demoUserId,
        personId: aarav.id,
        amount: const Money.fromMinorUnits(120000),
        direction: LedgerDirection.owedToMe,
        note: 'Split dinner bill',
        date: now.subtract(const Duration(days: 6)),
        createdAt: now.subtract(const Duration(days: 6)),
      ),
      LedgerEntry(
        id: 'demo-le-2',
        userId: demoUserId,
        personId: priya.id,
        amount: const Money.fromMinorUnits(45000),
        direction: LedgerDirection.iOwe,
        note: 'Movie tickets',
        date: now.subtract(const Duration(days: 3)),
        createdAt: now.subtract(const Duration(days: 3)),
      ),
    ]);

    await db.replaceRecurringExpenses(demoUserId, [
      RecurringExpense(
        id: 'demo-rec-1',
        userId: demoUserId,
        name: 'Apartment Rent',
        categoryId: 'bills',
        amount: const Money.fromMinorUnits(1800000),
        frequency: 'monthly',
        nextDate: DateTime(now.year, now.month, 28),
        isActive: true,
        createdAt: now.subtract(const Duration(days: 90)),
      ),
    ]);

    await db.replaceSubscriptions(demoUserId, [
      Subscription(
        id: 'demo-sub-1',
        userId: demoUserId,
        name: 'Music Plus',
        amount: const Money.fromMinorUnits(19900),
        categoryId: 'entertainment',
        billingCycle: 'monthly',
        nextRenewalDate: DateTime(now.year, now.month + 1, 5),
        isActive: true,
      ),
    ]);
  }
}
