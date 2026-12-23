part of 'artha_local_db.dart';

extension ArthaLocalDbAccountsDao on ArthaLocalDb {
  // Accounts DAO
  Future<void> replaceAccounts(
    String userId,
    List<Account> accounts,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete('accounts', where: 'user_id = ?', whereArgs: [userId]);
      final batch = txn.batch();
      for (final account in accounts) {
        batch.insert(
          'accounts',
          _accountToRow(account),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertAccount(Account account) async {
    await _db.insert(
      'accounts',
      _accountToRow(account),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setAccountArchived(
    String id,
    String userId,
    bool isArchived,
  ) async {
    await _db.update(
      'accounts',
      {'is_archived': isArchived ? 1 : 0},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<Account>> getAccounts(String userId) async {
    final rows = await _db.query(
      'accounts',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'is_archived ASC, LOWER(name) ASC',
    );
    return rows.map(_accountFromRow).toList();
  }

  // Incomes DAO
  Future<void> replaceAllIncomes(
    String userId,
    List<Income> incomes,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete('incomes', where: 'user_id = ?', whereArgs: [userId]);
      final batch = txn.batch();
      for (final income in incomes) {
        batch.insert(
          'incomes',
          _incomeToRow(income),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> replaceMonthIncomes(
    String userId,
    DateTime month,
    List<Income> incomes,
  ) async {
    final ym = _yearMonthOf(month);
    await _db.transaction((txn) async {
      await txn.delete(
        'incomes',
        where: 'user_id = ? AND year_month = ?',
        whereArgs: [userId, ym],
      );
      final batch = txn.batch();
      for (final income in incomes) {
        batch.insert(
          'incomes',
          _incomeToRow(income),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertIncome(Income income) async {
    await _db.insert(
      'incomes',
      _incomeToRow(income),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteIncome(String id, String userId) async {
    await _db.delete(
      'incomes',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<Income>> getAllIncomes(String userId) async {
    final rows = await _db.query(
      'incomes',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'income_date DESC, created_at DESC',
    );
    return rows.map(_incomeFromRow).toList();
  }

  Future<List<Income>> getIncomesForMonth(
    String userId,
    DateTime month,
  ) async {
    final rows = await _db.query(
      'incomes',
      where: 'user_id = ? AND year_month = ?',
      whereArgs: [userId, _yearMonthOf(month)],
      orderBy: 'income_date DESC, created_at DESC',
    );
    return rows.map(_incomeFromRow).toList();
  }
}
