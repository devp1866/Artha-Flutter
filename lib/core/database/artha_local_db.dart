import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/utils/money.dart';
import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/tags/models/tag.dart';
import 'encrypted_db_opener.dart';

/// Indexed SQLite local store for offline-first financial records, recurring
/// schedules, subscriptions, sync queues, and dead-letter recovery.
class ArthaLocalDb {
  static const int schemaVersion = 3;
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
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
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
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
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

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        amount INTEGER NOT NULL,
        expense_date TEXT NOT NULL,
        year_month TEXT NOT NULL,
        note TEXT,
        import_job_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        tags_json TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_user_month '
      'ON expenses(user_id, year_month, expense_date DESC, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_user_date '
      'ON expenses(user_id, expense_date DESC, created_at DESC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ledger_people (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_people_user '
      'ON ledger_people(user_id, name)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ledger_entries (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        amount INTEGER NOT NULL,
        direction TEXT NOT NULL,
        note TEXT,
        entry_date TEXT NOT NULL,
        is_settled INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_entries_user_person '
      'ON ledger_entries(user_id, person_id, is_settled, entry_date DESC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_categories (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        icon TEXT,
        color TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_custom_categories_user '
      'ON custom_categories(user_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tags (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        color TEXT,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tags_user '
      'ON tags(user_id, name)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_expenses (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category_id TEXT,
        amount INTEGER NOT NULL,
        frequency TEXT NOT NULL,
        next_date TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_recurring_user_next '
      'ON recurring_expenses(user_id, next_date ASC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS subscriptions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category_id TEXT NOT NULL,
        billing_cycle TEXT NOT NULL,
        next_renewal_date TEXT NOT NULL,
        is_active INTEGER NOT NULL,
        previous_amount INTEGER,
        amount_changed_at TEXT,
        updated_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_subscriptions_user_renewal '
      'ON subscriptions(user_id, next_renewal_date ASC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_queue (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_offline_queue_user_created '
      'ON offline_queue(user_id, created_at ASC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS failed_mutations (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        error_message TEXT NOT NULL,
        failed_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_failed_mutations_user '
      'ON failed_mutations(user_id, failed_at DESC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        user_id TEXT NOT NULL,
        meta_key TEXT NOT NULL,
        meta_value TEXT NOT NULL,
        PRIMARY KEY (user_id, meta_key)
      )
    ''');
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _migrateV1RealToV2IntegerPaise(db);
    }
    if (oldVersion < 3) {
      await _migrateV2AddUpdatedAt(db);
    }
  }

  /// Adds nullable `updated_at TEXT` columns for two-device conflict detection
  /// without touching any existing rows or queued mutations.
  static Future<void> _migrateV2AddUpdatedAt(Database db) async {
    const tables = [
      'expenses',
      'ledger_people',
      'ledger_entries',
      'custom_categories',
      'tags',
      'recurring_expenses',
      'subscriptions',
    ];
    for (final table in tables) {
      final cols = await db.rawQuery('PRAGMA table_info($table)');
      final hasCol = cols.any((c) => c['name'] == 'updated_at');
      if (!hasCol) {
        await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT');
      }
    }
  }

  /// Migrates all monetary columns from `REAL` (v1) to `INTEGER` paise (v2)
  /// using `CAST(ROUND(amount * 100) AS INTEGER)` without losing any rows,
  /// indexes, metadata, or queued offline mutations.
  static Future<void> _migrateV1RealToV2IntegerPaise(Database db) async {
    // 1. expenses
    await db.execute('''
      CREATE TABLE expenses_v2 (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        amount INTEGER NOT NULL,
        expense_date TEXT NOT NULL,
        year_month TEXT NOT NULL,
        note TEXT,
        import_job_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        tags_json TEXT NOT NULL
      )
    ''');
    await db.execute('''
      INSERT INTO expenses_v2 (
        id, user_id, category_id, amount, expense_date, year_month,
        note, import_job_id, created_at, tags_json
      )
      SELECT
        id, user_id, category_id, CAST(ROUND(amount * 100) AS INTEGER),
        expense_date, year_month, note, import_job_id, created_at, tags_json
      FROM expenses
    ''');
    await db.execute('DROP TABLE expenses');
    await db.execute('ALTER TABLE expenses_v2 RENAME TO expenses');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_user_month '
      'ON expenses(user_id, year_month, expense_date DESC, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_user_date '
      'ON expenses(user_id, expense_date DESC, created_at DESC)',
    );

    // 2. ledger_entries
    await db.execute('''
      CREATE TABLE ledger_entries_v2 (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        amount INTEGER NOT NULL,
        direction TEXT NOT NULL,
        note TEXT,
        entry_date TEXT NOT NULL,
        is_settled INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute('''
      INSERT INTO ledger_entries_v2 (
        id, user_id, person_id, amount, direction, note,
        entry_date, is_settled, created_at
      )
      SELECT
        id, user_id, person_id, CAST(ROUND(amount * 100) AS INTEGER),
        direction, note, entry_date, is_settled, created_at
      FROM ledger_entries
    ''');
    await db.execute('DROP TABLE ledger_entries');
    await db.execute('ALTER TABLE ledger_entries_v2 RENAME TO ledger_entries');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_entries_user_person '
      'ON ledger_entries(user_id, person_id, is_settled, entry_date DESC)',
    );

    // 3. recurring_expenses
    await db.execute('''
      CREATE TABLE recurring_expenses_v2 (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category_id TEXT,
        amount INTEGER NOT NULL,
        frequency TEXT NOT NULL,
        next_date TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute('''
      INSERT INTO recurring_expenses_v2 (
        id, user_id, name, category_id, amount, frequency,
        next_date, is_active, created_at
      )
      SELECT
        id, user_id, name, category_id, CAST(ROUND(amount * 100) AS INTEGER),
        frequency, next_date, is_active, created_at
      FROM recurring_expenses
    ''');
    await db.execute('DROP TABLE recurring_expenses');
    await db.execute(
      'ALTER TABLE recurring_expenses_v2 RENAME TO recurring_expenses',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_recurring_user_next '
      'ON recurring_expenses(user_id, next_date ASC)',
    );

    // 4. subscriptions (includes nullable previous_amount)
    await db.execute('''
      CREATE TABLE subscriptions_v2 (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category_id TEXT NOT NULL,
        billing_cycle TEXT NOT NULL,
        next_renewal_date TEXT NOT NULL,
        is_active INTEGER NOT NULL,
        previous_amount INTEGER,
        amount_changed_at TEXT,
        updated_at TEXT
      )
    ''');
    await db.execute('''
      INSERT INTO subscriptions_v2 (
        id, user_id, name, amount, category_id, billing_cycle,
        next_renewal_date, is_active, previous_amount, amount_changed_at
      )
      SELECT
        id, user_id, name, CAST(ROUND(amount * 100) AS INTEGER), category_id,
        billing_cycle, next_renewal_date, is_active,
        CASE
          WHEN previous_amount IS NULL THEN NULL
          ELSE CAST(ROUND(previous_amount * 100) AS INTEGER)
        END,
        amount_changed_at
      FROM subscriptions
    ''');
    await db.execute('DROP TABLE subscriptions');
    await db.execute('ALTER TABLE subscriptions_v2 RENAME TO subscriptions');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_subscriptions_user_renewal '
      'ON subscriptions(user_id, next_renewal_date ASC)',
    );
  }

  /// Exposes transactional execution for atomic multi-table operations such as
  /// legacy SharedPreferences migration.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) =>
      _db.transaction(action);

  Future<void> close() async {
    await _db.close();
  }

  // ===========================================================================
  // Helpers — Row <-> Model mapping
  // ===========================================================================

  static String yearMonthOf(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  static Map<String, Object?> expenseToRow(Expense e) => {
        'id': e.id,
        'user_id': e.userId,
        'category_id': e.categoryId,
        'amount': e.amount.minorUnits,
        'expense_date': e.date.toIso8601String(),
        'year_month': yearMonthOf(e.date),
        'note': e.note,
        'import_job_id': e.importJobId,
        'created_at': e.createdAt.toIso8601String(),
        'updated_at': e.updatedAt,
        'tags_json': jsonEncode(e.tags.map((t) => t.toMap()).toList()),
      };

  static Expense expenseFromRow(Map<String, Object?> row) {
    final rawTags = row['tags_json'] as String? ?? '[]';
    final decodedTags = jsonDecode(rawTags) as List<dynamic>;
    return Expense(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      categoryId: row['category_id'] as String,
      amount: Money.fromMinorUnits((row['amount'] as num).toInt()),
      date: DateTime.parse(row['expense_date'] as String),
      note: row['note'] as String?,
      importJobId: row['import_job_id'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: row['updated_at'] as String?,
      tags: decodedTags
          .map((t) => Tag.fromMap(Map<String, dynamic>.from(t as Map)))
          .toList(),
    );
  }

  static Map<String, Object?> ledgerPersonToRow(LedgerPerson pItem) => {
        'id': pItem.id,
        'user_id': pItem.userId,
        'name': pItem.name,
        'created_at': pItem.createdAt.toIso8601String(),
        'updated_at': pItem.updatedAt,
      };

  static LedgerPerson ledgerPersonFromRow(Map<String, Object?> row) =>
      LedgerPerson(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        name: row['name'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
        updatedAt: row['updated_at'] as String?,
      );

  static Map<String, Object?> ledgerEntryToRow(LedgerEntry e) => {
        'id': e.id,
        'user_id': e.userId,
        'person_id': e.personId,
        'amount': e.amount.minorUnits,
        'direction': e.direction.toDbString(),
        'note': e.note,
        'entry_date': e.date.toIso8601String(),
        'is_settled': e.isSettled ? 1 : 0,
        'created_at': e.createdAt.toIso8601String(),
        'updated_at': e.updatedAt,
      };

  static LedgerEntry ledgerEntryFromRow(Map<String, Object?> row) =>
      LedgerEntry(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        personId: row['person_id'] as String,
        amount: Money.fromMinorUnits((row['amount'] as num).toInt()),
        direction: LedgerDirection.fromString(row['direction'] as String),
        note: row['note'] as String?,
        date: DateTime.parse(row['entry_date'] as String),
        isSettled: ((row['is_settled'] as num?) ?? 0) == 1,
        createdAt: DateTime.parse(row['created_at'] as String),
        updatedAt: row['updated_at'] as String?,
      );

  static Map<String, Object?> customCategoryToRow(CustomCategory c) => {
        'id': c.id,
        'user_id': c.userId,
        'name': c.name,
        'icon': c.icon,
        'color': c.color,
        'created_at': c.createdAt.toIso8601String(),
        'updated_at': c.updatedAt,
      };

  static CustomCategory customCategoryFromRow(Map<String, Object?> row) =>
      CustomCategory(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        name: row['name'] as String,
        icon: row['icon'] as String?,
        color: row['color'] as String?,
        createdAt: DateTime.parse(row['created_at'] as String),
        updatedAt: row['updated_at'] as String?,
      );

  static Map<String, Object?> tagToRow(Tag t) => {
        'id': t.id,
        'user_id': t.userId,
        'name': t.name,
        'color': t.color,
        'updated_at': t.updatedAt,
      };

  static Tag tagFromRow(Map<String, Object?> row) => Tag(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        name: row['name'] as String,
        color: row['color'] as String?,
        updatedAt: row['updated_at'] as String?,
      );

  static Map<String, Object?> recurringToRow(RecurringExpense r) => {
        'id': r.id,
        'user_id': r.userId,
        'name': r.name,
        'category_id': r.categoryId,
        'amount': r.amount.minorUnits,
        'frequency': r.frequency,
        'next_date': r.nextDate.toIso8601String(),
        'is_active': r.isActive ? 1 : 0,
        'created_at': r.createdAt.toIso8601String(),
        'updated_at': r.updatedAt,
      };

  static RecurringExpense recurringFromRow(Map<String, Object?> row) =>
      RecurringExpense(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        name: row['name'] as String,
        categoryId: row['category_id'] as String?,
        amount: Money.fromMinorUnits((row['amount'] as num).toInt()),
        frequency: row['frequency'] as String,
        nextDate: DateTime.parse(row['next_date'] as String),
        isActive: ((row['is_active'] as num?) ?? 1) == 1,
        createdAt: DateTime.parse(row['created_at'] as String),
        updatedAt: row['updated_at'] as String?,
      );

  static Map<String, Object?> subscriptionToRow(
    Subscription s, {
    Money? previousAmount,
    DateTime? amountChangedAt,
  }) =>
      {
        'id': s.id,
        'user_id': s.userId,
        'name': s.name,
        'amount': s.amount.minorUnits,
        'category_id': s.categoryId,
        'billing_cycle': s.billingCycle,
        'next_renewal_date': s.nextRenewalDate.toIso8601String(),
        'is_active': s.isActive ? 1 : 0,
        'previous_amount': previousAmount?.minorUnits,
        'amount_changed_at': amountChangedAt?.toIso8601String(),
        'updated_at': s.updatedAt,
      };

  static Subscription subscriptionFromRow(Map<String, Object?> row) =>
      Subscription(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        name: row['name'] as String,
        amount: Money.fromMinorUnits((row['amount'] as num).toInt()),
        categoryId: row['category_id'] as String,
        billingCycle: row['billing_cycle'] as String,
        nextRenewalDate: DateTime.parse(row['next_renewal_date'] as String),
        isActive: ((row['is_active'] as num?) ?? 1) == 1,
        updatedAt: row['updated_at'] as String?,
      );

  // ===========================================================================
  // Expenses DAO
  // ===========================================================================

  Future<void> replaceMonthExpenses(
    String userId,
    DateTime month,
    List<Expense> expenses,
  ) async {
    final ym = yearMonthOf(month);
    await _db.transaction((txn) async {
      await txn.delete(
        'expenses',
        where: 'user_id = ? AND year_month = ?',
        whereArgs: [userId, ym],
      );
      final batch = txn.batch();
      for (final e in expenses) {
        batch.insert(
          'expenses',
          expenseToRow(e),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> replaceAllExpenses(
    String userId,
    List<Expense> expenses,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'expenses',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final e in expenses) {
        batch.insert(
          'expenses',
          expenseToRow(e),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertExpense(Expense expense) async {
    await _db.insert(
      'expenses',
      expenseToRow(expense),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteExpense(String id, String userId) async {
    await _db.delete(
      'expenses',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<Expense>> getExpensesForMonth(
    String userId,
    DateTime month,
  ) async {
    final rows = await _db.query(
      'expenses',
      where: 'user_id = ? AND year_month = ?',
      whereArgs: [userId, yearMonthOf(month)],
      orderBy: 'expense_date DESC, created_at DESC',
    );
    return rows.map(expenseFromRow).toList();
  }

  Future<List<Expense>> getAllExpenses(String userId) async {
    final rows = await _db.query(
      'expenses',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'expense_date DESC, created_at DESC',
    );
    return rows.map(expenseFromRow).toList();
  }

  /// Scalable SQL-indexed paginated expense query for large local ledgers.
  Future<List<Expense>> queryExpensesPage({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    String? searchText,
    int sortType = 0,
  }) async {
    final whereClauses = <String>['user_id = ?'];
    final whereArgs = <Object?>[userId];

    if (dateFrom != null) {
      whereClauses.add('expense_date >= ?');
      whereArgs.add(
        DateTime(dateFrom.year, dateFrom.month, dateFrom.day).toIso8601String(),
      );
    }
    if (dateTo != null) {
      final exclusiveEnd =
          DateTime(dateTo.year, dateTo.month, dateTo.day + 1);
      whereClauses.add('expense_date < ?');
      whereArgs.add(exclusiveEnd.toIso8601String());
    }
    if (categoryIds != null && categoryIds.isNotEmpty) {
      final placeholders = List.filled(categoryIds.length, '?').join(', ');
      whereClauses.add('category_id IN ($placeholders)');
      whereArgs.addAll(categoryIds);
    }
    if (searchText != null && searchText.trim().isNotEmpty) {
      whereClauses.add("LOWER(COALESCE(note, '')) LIKE ?");
      whereArgs.add('%${searchText.trim().toLowerCase()}%');
    }

    final orderBy = switch (sortType) {
      1 => 'expense_date ASC, created_at ASC',
      2 => 'amount DESC, expense_date DESC',
      3 => 'amount ASC, expense_date DESC',
      _ => 'expense_date DESC, created_at DESC',
    };

    final rows = await _db.query(
      'expenses',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: pageSize,
      offset: page * pageSize,
    );
    return rows.map(expenseFromRow).toList();
  }

  /// Indexed SQL aggregation of category totals for a given month.
  Future<Map<String, Money>> getMonthlyCategoryTotals(
    String userId,
    DateTime month,
  ) async {
    final rows = await _db.rawQuery(
      'SELECT category_id, COALESCE(SUM(amount), 0) AS total '
      'FROM expenses WHERE user_id = ? AND year_month = ? '
      'GROUP BY category_id',
      [userId, yearMonthOf(month)],
    );
    return {
      for (final row in rows)
        row['category_id'] as String:
            Money.fromMinorUnits((row['total'] as num).toInt()),
    };
  }

  // ===========================================================================
  // Ledger DAO
  // ===========================================================================

  Future<void> replaceLedgerPeople(
    String userId,
    List<LedgerPerson> people,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'ledger_people',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final person in people) {
        batch.insert(
          'ledger_people',
          ledgerPersonToRow(person),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertLedgerPerson(LedgerPerson person) async {
    await _db.insert(
      'ledger_people',
      ledgerPersonToRow(person),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteLedgerPerson(String id, String userId) async {
    await _db.delete(
      'ledger_people',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<LedgerPerson>> getLedgerPeople(String userId) async {
    final rows = await _db.query(
      'ledger_people',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(ledgerPersonFromRow).toList();
  }

  Future<void> replaceLedgerEntries(
    String userId,
    List<LedgerEntry> entries,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'ledger_entries',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final entry in entries) {
        batch.insert(
          'ledger_entries',
          ledgerEntryToRow(entry),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertLedgerEntry(LedgerEntry entry) async {
    await _db.insert(
      'ledger_entries',
      ledgerEntryToRow(entry),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> settleLedgerEntry(
    String id,
    String userId,
    bool isSettled,
  ) async {
    await _db.update(
      'ledger_entries',
      {'is_settled': isSettled ? 1 : 0},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<void> settleAllLedgerEntriesForPerson(
    String personId,
    String userId,
  ) async {
    await _db.update(
      'ledger_entries',
      {'is_settled': 1},
      where: 'person_id = ? AND user_id = ? AND is_settled = 0',
      whereArgs: [personId, userId],
    );
  }

  Future<void> deleteLedgerEntry(String id, String userId) async {
    await _db.delete(
      'ledger_entries',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<LedgerEntry>> getLedgerEntries(String userId) async {
    final rows = await _db.query(
      'ledger_entries',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'entry_date DESC, created_at DESC',
    );
    return rows.map(ledgerEntryFromRow).toList();
  }

  // ===========================================================================
  // Custom Categories & Tags DAO
  // ===========================================================================

  Future<void> replaceCustomCategories(
    String userId,
    List<CustomCategory> categories,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'custom_categories',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final c in categories) {
        batch.insert(
          'custom_categories',
          customCategoryToRow(c),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertCustomCategory(CustomCategory category) async {
    await _db.insert(
      'custom_categories',
      customCategoryToRow(category),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCustomCategory(String id, String userId) async {
    await _db.delete(
      'custom_categories',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<CustomCategory>> getCustomCategories(String userId) async {
    final rows = await _db.query(
      'custom_categories',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(customCategoryFromRow).toList();
  }

  Future<void> replaceTags(String userId, List<Tag> tags) async {
    await _db.transaction((txn) async {
      await txn.delete('tags', where: 'user_id = ?', whereArgs: [userId]);
      final batch = txn.batch();
      for (final t in tags) {
        batch.insert(
          'tags',
          tagToRow(t),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertTag(Tag tag) async {
    await _db.insert(
      'tags',
      tagToRow(tag),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTag(String id, String userId) async {
    await _db.delete(
      'tags',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<Tag>> getTags(String userId) async {
    final rows = await _db.query(
      'tags',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(tagFromRow).toList();
  }

  // ===========================================================================
  // Recurring Expenses & Subscriptions DAO
  // ===========================================================================

  Future<void> replaceRecurringExpenses(
    String userId,
    List<RecurringExpense> items,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'recurring_expenses',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final item in items) {
        batch.insert(
          'recurring_expenses',
          recurringToRow(item),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertRecurringExpense(RecurringExpense item) async {
    await _db.insert(
      'recurring_expenses',
      recurringToRow(item),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRecurringExpense(String id, String userId) async {
    await _db.delete(
      'recurring_expenses',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<RecurringExpense>> getRecurringExpenses(String userId) async {
    final rows = await _db.query(
      'recurring_expenses',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'next_date ASC',
    );
    return rows.map(recurringFromRow).toList();
  }

  /// Replaces cached subscriptions while preserving local `previous_amount`
  /// history whenever an amount change is detected between updates.
  Future<void> replaceSubscriptions(
    String userId,
    List<Subscription> items,
  ) async {
    await _db.transaction((txn) async {
      final existingRows = await txn.query(
        'subscriptions',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final priorById = {
        for (final r in existingRows) r['id'] as String: r,
      };

      await txn.delete(
        'subscriptions',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final s in items) {
        final prevRow = priorById[s.id];
        Money? prevAmount = prevRow?['previous_amount'] != null
            ? Money.fromMinorUnits((prevRow!['previous_amount'] as num).toInt())
            : null;
        DateTime? changedAt = prevRow?['amount_changed_at'] != null
            ? DateTime.tryParse(prevRow!['amount_changed_at'] as String)
            : null;

        final oldStoredAmount = prevRow?['amount'] != null
            ? Money.fromMinorUnits((prevRow!['amount'] as num).toInt())
            : null;
        if (oldStoredAmount != null && oldStoredAmount != s.amount) {
          prevAmount = oldStoredAmount;
          changedAt = DateTime.now();
        }

        batch.insert(
          'subscriptions',
          subscriptionToRow(
            s,
            previousAmount: prevAmount,
            amountChangedAt: changedAt,
          ),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertSubscription(
    Subscription sub, {
    Money? explicitPreviousAmount,
  }) async {
    final existing = await _db.query(
      'subscriptions',
      where: 'id = ?',
      whereArgs: [sub.id],
      limit: 1,
    );
    Money? prevAmount = explicitPreviousAmount;
    DateTime? changedAt =
        explicitPreviousAmount != null ? DateTime.now() : null;

    if (prevAmount == null && existing.isNotEmpty) {
      final row = existing.first;
      final oldAmt = Money.fromMinorUnits((row['amount'] as num).toInt());
      if (oldAmt != sub.amount) {
        prevAmount = oldAmt;
        changedAt = DateTime.now();
      } else {
        prevAmount = row['previous_amount'] != null
            ? Money.fromMinorUnits((row['previous_amount'] as num).toInt())
            : null;
        changedAt = row['amount_changed_at'] != null
            ? DateTime.tryParse(row['amount_changed_at'] as String)
            : null;
      }
    }

    await _db.insert(
      'subscriptions',
      subscriptionToRow(
        sub,
        previousAmount: prevAmount,
        amountChangedAt: changedAt,
      ),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Subscription>> getSubscriptions(String userId) async {
    final rows = await _db.query(
      'subscriptions',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'next_renewal_date ASC',
    );
    return rows.map(subscriptionFromRow).toList();
  }

  Future<Map<String, ({Money previousAmount, DateTime? changedAt})>>
      getSubscriptionPriceChanges(String userId) async {
    final rows = await _db.query(
      'subscriptions',
      columns: ['id', 'amount', 'previous_amount', 'amount_changed_at'],
      where: 'user_id = ? AND previous_amount IS NOT NULL',
      whereArgs: [userId],
    );
    final result = <String, ({Money previousAmount, DateTime? changedAt})>{};
    for (final r in rows) {
      final prev = Money.fromMinorUnits((r['previous_amount'] as num).toInt());
      final curr = Money.fromMinorUnits((r['amount'] as num).toInt());
      if (curr != prev) {
        result[r['id'] as String] = (
          previousAmount: prev,
          changedAt: r['amount_changed_at'] != null
              ? DateTime.tryParse(r['amount_changed_at'] as String)
              : null,
        );
      }
    }
    return result;
  }

  // ===========================================================================
  // Offline Queue & Dead-Letter Vault DAO
  // ===========================================================================

  Future<List<Map<String, Object?>>> getAllQueueRows() =>
      _db.query('offline_queue', orderBy: 'created_at ASC');

  Future<void> insertQueueRow({
    required String id,
    required String userId,
    required String action,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
  }) async {
    await _db.insert(
      'offline_queue',
      {
        'id': id,
        'user_id': userId,
        'action': action,
        'payload_json': jsonEncode(payload),
        'created_at': createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteQueueRow(String mutationId) async {
    await _db.delete(
      'offline_queue',
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  Future<void> clearQueueForUser(String userId) async {
    await _db.delete(
      'offline_queue',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  Future<List<Map<String, Object?>>> getAllFailedRows() =>
      _db.query('failed_mutations', orderBy: 'failed_at DESC');

  Future<void> upsertFailedRow({
    required String id,
    required String userId,
    required String action,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
    required String errorMessage,
    required DateTime failedAt,
  }) async {
    await _db.insert(
      'failed_mutations',
      {
        'id': id,
        'user_id': userId,
        'action': action,
        'payload_json': jsonEncode(payload),
        'created_at': createdAt.toIso8601String(),
        'error_message': errorMessage,
        'failed_at': failedAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteFailedRow(String mutationId) async {
    await _db.delete(
      'failed_mutations',
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  // ===========================================================================
  // Sync Metadata & Complete GDPR User Purge
  // ===========================================================================

  Future<String?> getMeta(String userId, String key) async {
    final rows = await _db.query(
      'sync_meta',
      columns: ['meta_value'],
      where: 'user_id = ? AND meta_key = ?',
      whereArgs: [userId, key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['meta_value'] as String?;
  }

  Future<void> setMeta(String userId, String key, String value) async {
    await _db.insert(
      'sync_meta',
      {
        'user_id': userId,
        'meta_key': key,
        'meta_value': value,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> getAllMetaForUser(String userId) async {
    final rows = await _db.query(
      'sync_meta',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return {
      for (final r in rows) r['meta_key'] as String: r['meta_value'] as String,
    };
  }

  Future<void> clearUserData(String userId) async {
    const userTables = [
      'expenses',
      'ledger_people',
      'ledger_entries',
      'custom_categories',
      'tags',
      'recurring_expenses',
      'subscriptions',
      'offline_queue',
      'failed_mutations',
      'sync_meta',
    ];
    await _db.transaction((txn) async {
      for (final table in userTables) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
    });
  }
}
