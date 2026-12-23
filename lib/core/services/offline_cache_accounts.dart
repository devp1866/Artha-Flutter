part of 'offline_cache_service.dart';

extension OfflineCacheAccountsAndIncomes on OfflineCacheService {
  // Accounts
  Future<void> cacheAccounts(String userId, List<Account> accounts) async {
    try {
      final db = _db;
      if (db != null) {
        _accounts[userId] = List<Account>.from(accounts);
        await db.replaceAccounts(userId, accounts);
        await db.setMeta(userId, 'cached_accounts', '1');
        return;
      }
      await _prefs.setString(
        _accountsKey(userId),
        jsonEncode(accounts.map((a) => a.toMap()).toList()),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_accounts');
    }
  }

  List<Account>? getCachedAccounts(String userId) {
    try {
      if (_db != null) {
        final list = _accounts[userId];
        return list != null ? List<Account>.from(list) : null;
      }
      final raw = _prefs.getString(_accountsKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Account.fromMap(Map<String, dynamic>.from(m as Map)))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_accounts');
      return null;
    }
  }

  Future<void> saveLocalAccount(Account account) async {
    final list = List<Account>.from(getCachedAccounts(account.userId) ?? []);
    final idx = list.indexWhere((a) => a.id == account.id);
    if (idx >= 0) {
      list[idx] = account;
    } else {
      list.add(account);
    }
    list.sort((a, b) {
      if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    final db = _db;
    if (db != null) {
      _accounts[account.userId] = list;
      await db.upsertAccount(account);
      await db.setMeta(account.userId, 'cached_accounts', '1');
      return;
    }
    await cacheAccounts(account.userId, list);
  }

  Future<void> setLocalAccountArchived(
    String id,
    String userId,
    bool isArchived,
  ) async {
    final db = _db;
    if (db != null) {
      final list = _accounts[userId];
      if (list != null) {
        final idx = list.indexWhere((a) => a.id == id);
        if (idx >= 0) {
          list[idx] = list[idx].copyWith(isArchived: isArchived);
        }
      }
      await db.setAccountArchived(id, userId, isArchived);
      return;
    }
    final list = getCachedAccounts(userId);
    if (list == null) return;
    final idx = list.indexWhere((a) => a.id == id);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(isArchived: isArchived);
      await cacheAccounts(userId, list);
    }
  }

  // Incomes
  Future<void> cacheAllIncomes(String userId, List<Income> incomes) async {
    try {
      final db = _db;
      if (db != null) {
        _incomesByUser[userId] = {for (final i in incomes) i.id: i};
        _seededAllIncomes.add(userId);
        await db.replaceAllIncomes(userId, incomes);
        await db.setMeta(userId, 'cached_all_incomes', '1');
        return;
      }
      await _prefs.setString(
        _incomesKey(userId),
        jsonEncode(incomes.map((i) => i.toMap()).toList()),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_incomes');
    }
  }

  List<Income>? getCachedAllIncomes(String userId) {
    try {
      if (_db != null) {
        if (!_seededAllIncomes.contains(userId)) return null;
        final list = (_incomesByUser[userId]?.values ?? const <Income>[])
            .toList()
          ..sort((a, b) {
            final dCmp = b.date.compareTo(a.date);
            return dCmp != 0 ? dCmp : b.createdAt.compareTo(a.createdAt);
          });
        return list;
      }
      final raw = _prefs.getString(_incomesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Income.fromMap(Map<String, dynamic>.from(m as Map)))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_incomes');
      return null;
    }
  }

  Future<void> saveLocalIncome(Income income) async {
    final db = _db;
    if (db != null) {
      final map = _incomesByUser.putIfAbsent(income.userId, () => {});
      map[income.id] = income;
      _seededAllIncomes.add(income.userId);
      await db.upsertIncome(income);
      await db.setMeta(income.userId, 'cached_all_incomes', '1');
      return;
    }
    final list = getCachedAllIncomes(income.userId) ?? [];
    final idx = list.indexWhere((i) => i.id == income.id);
    if (idx >= 0) {
      list[idx] = income;
    } else {
      list.insert(0, income);
    }
    await cacheAllIncomes(income.userId, list);
  }

  Future<void> removeLocalIncome(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _incomesByUser[userId]?.remove(id);
      await db.deleteIncome(id, userId);
      return;
    }
    final list = getCachedAllIncomes(userId);
    if (list == null) return;
    list.removeWhere((i) => i.id == id);
    await cacheAllIncomes(userId, list);
  }
}
