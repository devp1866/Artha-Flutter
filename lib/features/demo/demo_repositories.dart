import 'package:uuid/uuid.dart';

import '../../core/database/artha_local_db.dart';
import '../../core/repositories/repository_interfaces.dart';
import '../accounts/models/account.dart';
import '../expenses/models/expense.dart';
import '../incomes/models/income.dart';

/// Strict local-only repositories used during Demo Mode so zero Supabase calls,
/// zero sync writes, and zero external side effects ever occur.

class DemoExpenseRepository implements IExpenseRepository {
  final ArthaLocalDb _db;
  DemoExpenseRepository(this._db);

  @override
  Future<List<Expense>> fetchAll({required String userId}) =>
      _db.getAllExpenses(userId);

  @override
  Future<List<Expense>> fetchMonth({
    required String userId,
    required DateTime month,
  }) =>
      _db.getExpensesForMonth(userId, month);

  @override
  Future<List<Expense>> fetchForRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) async {
    final all = await _db.getAllExpenses(userId);
    return all
        .where((e) => !e.date.isBefore(from) && !e.date.isAfter(to))
        .toList();
  }

  @override
  Future<List<Expense>> fetchPage({
    required String userId,
    required int page,
    int pageSize = 30,
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? categoryIds,
    List<String>? tagIds,
    String? searchText,
    int sortType = 0,
  }) =>
      _db.queryExpensesPage(
        userId: userId,
        page: page,
        pageSize: pageSize,
        dateFrom: dateFrom,
        dateTo: dateTo,
        categoryIds: categoryIds,
        searchText: searchText,
        sortType: sortType,
      );

  @override
  Future<Expense> insert(Expense expense) async {
    final saved =
        expense.id.isEmpty ? expense.copyWith(id: const Uuid().v4()) : expense;
    await _db.upsertExpense(saved);
    return saved;
  }

  @override
  Future<void> bulkInsert(List<Expense> expenses) async {
    for (final e in expenses) {
      await insert(e);
    }
  }

  @override
  Future<Expense> update(Expense expense) async {
    await _db.upsertExpense(expense);
    return expense;
  }

  @override
  Future<void> delete(String id, {String? userId}) =>
      _db.deleteExpense(id, userId ?? '');
}

class DemoAccountRepository implements IAccountRepository {
  final ArthaLocalDb _db;
  DemoAccountRepository(this._db);

  @override
  Future<List<Account>> fetchAll(String userId) => _db.getAccounts(userId);

  @override
  Future<List<Account>> ensureDefaultAccounts(String userId) =>
      _db.getAccounts(userId);

  @override
  Future<Account> insert(Account account) async {
    final saved =
        account.id.isEmpty ? account.copyWith(id: const Uuid().v4()) : account;
    await _db.upsertAccount(saved);
    return saved;
  }

  @override
  Future<Account> update(Account account) async {
    await _db.upsertAccount(account);
    return account;
  }

  @override
  Future<void> setArchived(
    String id, {
    required String userId,
    required bool isArchived,
  }) =>
      _db.setAccountArchived(id, userId, isArchived);
}

class DemoIncomeRepository implements IIncomeRepository {
  final ArthaLocalDb _db;
  DemoIncomeRepository(this._db);

  @override
  Future<List<Income>> fetchAll({required String userId}) =>
      _db.getAllIncomes(userId);

  @override
  Future<List<Income>> fetchMonth({
    required String userId,
    required DateTime month,
  }) =>
      _db.getIncomesForMonth(userId, month);

  @override
  Future<Income> insert(Income income) async {
    final saved =
        income.id.isEmpty ? income.copyWith(id: const Uuid().v4()) : income;
    await _db.upsertIncome(saved);
    return saved;
  }

  @override
  Future<Income> update(Income income) async {
    await _db.upsertIncome(income);
    return income;
  }

  @override
  Future<void> delete(String id, {String? userId}) =>
      _db.deleteIncome(id, userId ?? '');
}
