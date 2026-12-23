part of 'offline_cache_service.dart';

extension OfflineCacheExpenses on OfflineCacheService {
  Future<void> cacheMonthlyExpenses(
    String userId,
    DateTime month,
    List<Expense> expenses,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        final ym = ArthaLocalDb.yearMonthOf(month);
        final map = _expensesByUser.putIfAbsent(userId, () => {});
        map.removeWhere(
          (_, e) => e.date.year == month.year && e.date.month == month.month,
        );
        for (final e in expenses) {
          map[e.id] = e;
        }
        _seededMonthKeys.add(OfflineCacheService._monthSeedKey(userId, month));
        await db.replaceMonthExpenses(userId, month, expenses);
        await db.setMeta(userId, 'cached_ym_$ym', '1');
        return;
      }

      final jsonList = expenses.map((e) => e.toMap()).toList();
      await _prefs.setString(
        _monthlyExpensesKey(userId, month),
        jsonEncode(jsonList),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_monthly_expenses');
    }
  }

  List<Expense>? getCachedMonthlyExpenses(String userId, DateTime month) {
    try {
      if (_db != null) {
        final key = OfflineCacheService._monthSeedKey(userId, month);
        final map = _expensesByUser[userId];
        if (!_seededMonthKeys.contains(key) &&
            !_seededAllExpenses.contains(userId)) {
          return null;
        }
        final list = (map?.values ?? const <Expense>[])
            .where(
              (e) => e.date.year == month.year && e.date.month == month.month,
            )
            .toList()
          ..sort((a, b) {
            final dCmp = b.date.compareTo(a.date);
            return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
          });
        return list;
      }

      final raw = _prefs.getString(_monthlyExpensesKey(userId, month));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Expense.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_monthly_expenses');
      return null;
    }
  }

  Future<void> cacheAllExpenses(String userId, List<Expense> expenses) async {
    try {
      final db = _db;
      if (db != null) {
        final map = <String, Expense>{for (final e in expenses) e.id: e};
        _expensesByUser[userId] = map;
        _seededAllExpenses.add(userId);
        for (final e in expenses) {
          _seededMonthKeys
              .add(OfflineCacheService._monthSeedKey(userId, e.date));
        }
        await db.replaceAllExpenses(userId, expenses);
        await db.setMeta(userId, 'cached_all', '1');
        return;
      }

      final trimmed = expenses.take(200).map((e) => e.toMap()).toList();
      await _prefs.setString(_allExpensesKey(userId), jsonEncode(trimmed));
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_all_expenses');
    }
  }

  List<Expense>? getCachedAllExpenses(String userId) {
    try {
      if (_db != null) {
        if (!_seededAllExpenses.contains(userId)) return null;
        final list = (_expensesByUser[userId]?.values ?? const <Expense>[])
            .toList()
          ..sort((a, b) {
            final dCmp = b.date.compareTo(a.date);
            return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
          });
        return list;
      }

      final raw = _prefs.getString(_allExpensesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Expense.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_all_expenses');
      return null;
    }
  }

  Future<void> saveLocalExpense(Expense expense) async {
    final db = _db;
    if (db != null) {
      final map = _expensesByUser.putIfAbsent(expense.userId, () => {});
      map[expense.id] = expense;
      _seededAllExpenses.add(expense.userId);
      _seededMonthKeys.add(
        OfflineCacheService._monthSeedKey(expense.userId, expense.date),
      );
      await db.upsertExpense(expense);
      await db.setMeta(
        expense.userId,
        'cached_ym_${ArthaLocalDb.yearMonthOf(expense.date)}',
        '1',
      );
      await db.setMeta(expense.userId, 'cached_all', '1');
      return;
    }

    // Legacy SharedPreferences fallback (test compat when _db == null)
    final monthly =
        getCachedMonthlyExpenses(expense.userId, expense.date) ?? [];
    final existingIdx = monthly.indexWhere((e) => e.id == expense.id);
    if (existingIdx >= 0) {
      monthly[existingIdx] = expense;
    } else {
      monthly.insert(0, expense);
    }
    await cacheMonthlyExpenses(expense.userId, expense.date, monthly);

    final all = getCachedAllExpenses(expense.userId) ?? [];
    final allIdx = all.indexWhere((e) => e.id == expense.id);
    if (allIdx >= 0) {
      all[allIdx] = expense;
    } else {
      all.insert(0, expense);
    }
    await cacheAllExpenses(expense.userId, all);
  }

  Future<void> removeLocalExpense(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _expensesByUser[userId]?.remove(id);
      await db.deleteExpense(id, userId);
      return;
    }

    final all = getCachedAllExpenses(userId);
    if (all != null) {
      final updated = all.where((e) => e.id != id).toList();
      await cacheAllExpenses(userId, updated);
    }
    final keys = _prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith('artha_cache_expenses_${userId}_')) {
        try {
          final raw = _prefs.getString(key);
          if (raw != null) {
            final decoded = jsonDecode(raw) as List;
            final updated = decoded
                .where((m) => (m as Map<String, dynamic>)['id'] != id)
                .toList();
            await _prefs.setString(key, jsonEncode(updated));
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.remove_local_expense_pref');
        }
      }
    }
  }

  /// Returns all expenses cached across all months and all-expenses store.
  List<Expense> getAllLocallyCachedExpenses(String userId) {
    if (_db != null) {
      final list = (_expensesByUser[userId]?.values ?? const <Expense>[])
          .toList()
        ..sort((a, b) {
          final dCmp = b.date.compareTo(a.date);
          return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
        });
      return list;
    }

    final Map<String, Expense> map = {};
    final all = getCachedAllExpenses(userId);
    if (all != null) {
      for (final e in all) {
        map[e.id] = e;
      }
    }

    final keys = _prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith('artha_cache_expenses_${userId}_')) {
        try {
          final raw = _prefs.getString(key);
          if (raw != null && raw.isNotEmpty) {
            final decoded = jsonDecode(raw) as List;
            for (final m in decoded) {
              final exp = Expense.fromMap(m as Map<String, dynamic>);
              map[exp.id] = exp;
            }
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.get_all_local_expenses_pref');
        }
      }
    }

    final list = map.values.toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Indexed async SQLite query used for scalable offline history pagination.
  Future<List<Expense>> queryExpensesPageAsync({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    String? searchText,
    int sortType = 0,
  }) async {
    final db = _db;
    if (db != null) {
      return db.queryExpensesPage(
        userId: userId,
        page: page,
        pageSize: pageSize,
        dateFrom: dateFrom,
        dateTo: dateTo,
        categoryIds: categoryIds,
        searchText: searchText,
        sortType: sortType,
      );
    }

    var filtered = getAllLocallyCachedExpenses(userId);
    if (dateFrom != null) {
      filtered = filtered.where((e) => !e.date.isBefore(dateFrom)).toList();
    }
    if (dateTo != null) {
      final exclusiveEnd = dateTo.add(const Duration(days: 1));
      filtered = filtered.where((e) => e.date.isBefore(exclusiveEnd)).toList();
    }
    if (categoryIds != null && categoryIds.isNotEmpty) {
      filtered =
          filtered.where((e) => categoryIds.contains(e.categoryId)).toList();
    }
    if (searchText != null && searchText.isNotEmpty) {
      final q = searchText.toLowerCase();
      filtered = filtered
          .where((e) => e.note?.toLowerCase().contains(q) ?? false)
          .toList();
    }
    switch (sortType) {
      case 1:
        filtered.sort((a, b) => a.date.compareTo(b.date));
        break;
      case 2:
        filtered.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case 3:
        filtered.sort((a, b) => a.amount.compareTo(b.amount));
        break;
      default:
        filtered.sort((a, b) => b.date.compareTo(a.date));
    }
    final from = page * pageSize;
    if (from >= filtered.length) return const [];
    final end =
        (from + pageSize < filtered.length) ? from + pageSize : filtered.length;
    return filtered.sublist(from, end);
  }
}
