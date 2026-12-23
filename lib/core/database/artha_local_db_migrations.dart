part of 'artha_local_db.dart';

Future<void> _onCreateLocalSchema(Database db, int version) async {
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
      account_id TEXT,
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
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expenses_user_account '
    'ON expenses(user_id, account_id, expense_date DESC)',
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

  await _createAccountsAndIncomesTables(db);
}

Future<void> _createAccountsAndIncomesTables(Database db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS accounts (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      is_archived INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT
    )
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_accounts_user '
    'ON accounts(user_id, is_archived, name)',
  );

  await db.execute('''
    CREATE TABLE IF NOT EXISTS incomes (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      amount INTEGER NOT NULL,
      source TEXT NOT NULL,
      account_id TEXT,
      income_date TEXT NOT NULL,
      year_month TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT
    )
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_incomes_user_month '
    'ON incomes(user_id, year_month, income_date DESC, created_at DESC)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_incomes_user_date '
    'ON incomes(user_id, income_date DESC, created_at DESC)',
  );
}

Future<void> _onUpgradeLocalSchema(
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
  if (oldVersion < 4) {
    await _migrateV3AddAccountsAndIncomes(db);
  }
}

/// Phase 5A & 5B additive schema upgrade: creates `accounts` & `incomes` and
/// adds nullable `expenses.account_id` without modifying existing rows.
Future<void> _migrateV3AddAccountsAndIncomes(Database db) async {
  final cols = await db.rawQuery('PRAGMA table_info(expenses)');
  final hasAccountId = cols.any((c) => c['name'] == 'account_id');
  if (!hasAccountId) {
    await db.execute('ALTER TABLE expenses ADD COLUMN account_id TEXT');
  }
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expenses_user_account '
    'ON expenses(user_id, account_id, expense_date DESC)',
  );
  await _createAccountsAndIncomesTables(db);
}

/// Adds nullable `updated_at TEXT` columns for two-device conflict detection
/// without touching any existing rows or queued mutations.
Future<void> _migrateV2AddUpdatedAt(Database db) async {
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
Future<void> _migrateV1RealToV2IntegerPaise(Database db) async {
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
