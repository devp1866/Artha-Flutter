import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/utils/money.dart';
import '../../features/accounts/models/account.dart';
import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/incomes/models/income.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/tags/models/tag.dart';
import 'encrypted_db_opener.dart';

part 'artha_local_db_migrations.dart';
part 'artha_local_db_mappers.dart';
part 'artha_local_db_expenses_dao.dart';
part 'artha_local_db_ledger_dao.dart';
part 'artha_local_db_meta_dao.dart';
part 'artha_local_db_accounts_dao.dart';

/// Indexed SQLite local store for offline-first financial records, recurring
/// schedules, subscriptions, sync queues, and dead-letter recovery.
class ArthaLocalDb {
  static const int schemaVersion = 4;
  static const String _dbFileName = 'artha_local.db';

  final Database _db;

  ArthaLocalDb._(this._db);

  @visibleForTesting
  Database get rawDb => _db;

  /// Opens the persistent on-device SQLite database (or an injected [factory] /
  /// path for deterministic FFI unit testing).
  static Future<ArthaLocalDb> open({
    String? pathOverride,
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final dbPath = pathOverride ??
        (factory != null
            ? inMemoryDatabasePath
            : p.join(await getDatabasesPath(), _dbFileName));

    final db = await effectiveFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreateLocalSchema,
        onUpgrade: _onUpgradeLocalSchema,
      ),
    );
    return ArthaLocalDb._(db);
  }

  /// Opens the persistent SQLCipher-encrypted database on Android/iOS,
  /// migrating any legacy plaintext `artha_local.db` safely on first launch.
  static Future<ArthaLocalDb> openEncrypted({
    required String password,
    String? pathOverride,
  }) async {
    final db = await openEncryptedLocalDatabase(
      password: password,
      schemaVersion: schemaVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreateLocalSchema,
      onUpgrade: _onUpgradeLocalSchema,
      pathOverride: pathOverride,
    );
    return ArthaLocalDb._(db);
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
    try {
      await db.rawQuery('PRAGMA journal_mode = WAL');
    } catch (_) {
      // :memory: databases in FFI reject WAL and stay in MEMORY journal mode.
    }
  }

  /// Exposes transactional execution for atomic multi-table operations such as
  /// legacy SharedPreferences migration.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) =>
      _db.transaction(action);

  Future<void> close() async {
    await _db.close();
  }

  // Row <-> Model static forwarding helpers preserved for backwards compatibility.
  static String yearMonthOf(DateTime date) => _yearMonthOf(date);

  static Map<String, Object?> expenseToRow(Expense e) => _expenseToRow(e);

  static Expense expenseFromRow(Map<String, Object?> row) =>
      _expenseFromRow(row);

  static Map<String, Object?> ledgerPersonToRow(LedgerPerson pItem) =>
      _ledgerPersonToRow(pItem);

  static LedgerPerson ledgerPersonFromRow(Map<String, Object?> row) =>
      _ledgerPersonFromRow(row);

  static Map<String, Object?> ledgerEntryToRow(LedgerEntry e) =>
      _ledgerEntryToRow(e);

  static LedgerEntry ledgerEntryFromRow(Map<String, Object?> row) =>
      _ledgerEntryFromRow(row);

  static Map<String, Object?> customCategoryToRow(CustomCategory c) =>
      _customCategoryToRow(c);

  static CustomCategory customCategoryFromRow(Map<String, Object?> row) =>
      _customCategoryFromRow(row);

  static Map<String, Object?> tagToRow(Tag t) => _tagToRow(t);

  static Tag tagFromRow(Map<String, Object?> row) => _tagFromRow(row);

  static Map<String, Object?> recurringToRow(RecurringExpense r) =>
      _recurringToRow(r);

  static RecurringExpense recurringFromRow(Map<String, Object?> row) =>
      _recurringFromRow(row);

  static Map<String, Object?> subscriptionToRow(
    Subscription s, {
    Money? previousAmount,
    DateTime? amountChangedAt,
  }) =>
      _subscriptionToRow(
        s,
        previousAmount: previousAmount,
        amountChangedAt: amountChangedAt,
      );

  static Subscription subscriptionFromRow(Map<String, Object?> row) =>
      _subscriptionFromRow(row);

  static Map<String, Object?> accountToRow(Account a) => _accountToRow(a);

  static Account accountFromRow(Map<String, Object?> row) =>
      _accountFromRow(row);

  static Map<String, Object?> incomeToRow(Income i) => _incomeToRow(i);

  static Income incomeFromRow(Map<String, Object?> row) => _incomeFromRow(row);
}
