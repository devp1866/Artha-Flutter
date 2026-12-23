part of 'artha_local_db.dart';

extension ArthaLocalDbExpensesDao on ArthaLocalDb {
  Future<void> replaceMonthExpenses(
    String userId,
    DateTime month,
    List<Expense> expenses,
  ) async {
    final ym = _yearMonthOf(month);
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
          _expenseToRow(e),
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
          _expenseToRow(e),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertExpense(Expense expense) async {
    await _db.insert(
      'expenses',
      _expenseToRow(expense),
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
      whereArgs: [userId, _yearMonthOf(month)],
      orderBy: 'expense_date DESC, created_at DESC',
    );
    return rows.map(_expenseFromRow).toList();
  }

  Future<List<Expense>> getAllExpenses(String userId) async {
    final rows = await _db.query(
      'expenses',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'expense_date DESC, created_at DESC',
    );
    return rows.map(_expenseFromRow).toList();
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
    return rows.map(_expenseFromRow).toList();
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
      [userId, _yearMonthOf(month)],
    );
    return {
      for (final row in rows)
        row['category_id'] as String:
            Money.fromMinorUnits((row['total'] as num).toInt()),
    };
  }
}
