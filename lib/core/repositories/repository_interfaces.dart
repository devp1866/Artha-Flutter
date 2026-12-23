import '../../features/accounts/models/account.dart';
import '../../features/analytics/models/budget.dart';
import '../../features/categories/models/category.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/incomes/models/income.dart';
import '../../features/insights/models/insight_data.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/ledger/models/ledger_reminder.dart';
import '../../features/settings/models/import_job.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/tags/models/tag.dart';
import '../utils/money.dart';

/// Repository contracts decoupling UI/providers from Supabase and SQLite.
/// Enables clean unit tests and local-only implementations (e.g. Demo Mode).

abstract interface class IExpenseRepository {
  Future<List<Expense>> fetchMonth({
    required String userId,
    required DateTime month,
  });

  Future<List<Expense>> fetchAll({required String userId});

  Future<List<Expense>> fetchForRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  });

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
  });

  Future<Expense> insert(Expense expense);
  Future<void> bulkInsert(List<Expense> expenses);
  Future<Expense> update(Expense expense);
  Future<void> delete(String id, {String? userId});
}

abstract interface class ILedgerRepository {
  Future<List<LedgerPerson>> fetchPeople(String userId);
  Future<LedgerPerson> insertPerson(LedgerPerson person);
  Future<void> updatePerson(LedgerPerson person);
  Future<void> deletePerson(String id, {String? userId});

  Future<List<LedgerEntry>> fetchEntriesForPerson(String personId);
  Future<List<LedgerEntry>> fetchAllActiveEntries(String userId);
  Future<List<LedgerEntry>> fetchAllEntries(String userId);
  Future<LedgerEntry> insertEntry(LedgerEntry entry);
  Future<void> updateEntry(LedgerEntry entry);
  Future<void> settleEntry(String id, {bool isSettled = true, String? userId});
  Future<void> settleAllForPerson(String personId, {String? userId});
  Future<void> deleteEntry(String id, {String? userId});
  Future<void> resetLedger();

  Future<List<LedgerReminder>> fetchReminders(String userId);
  Future<void> insertReminder(LedgerReminder reminder);
  Future<void> markReminderDone(String id);
  Future<void> deleteReminder(String id);
}

abstract interface class ICategoryRepository {
  Future<List<CustomCategory>> fetchAll(String userId);
  Future<CustomCategory> upsert(CustomCategory category);
  Future<CustomCategory> saveCategory(CustomCategory category);
  Future<void> deleteCategory(String categoryId, String userId);
}

abstract interface class ITagRepository {
  Future<List<Tag>> fetchAll(String userId);
  Future<Tag> insert(Tag tag);
  Future<void> delete(String tagId, {String? userId});
}

abstract interface class IBudgetRepository {
  Future<List<Budget>> fetchForMonth({
    required String userId,
    required int year,
    required int month,
  });
  Future<List<Budget>> fetchAll(String userId);
  Future<void> insertBudget(Budget b);
  Future<void> updateBudget(Budget b);
  Future<void> deleteBudget(String id);
  Future<int> copyBudgetsFromMonth({
    required String userId,
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  });
}

abstract interface class IRecurringExpenseRepository {
  Future<List<RecurringExpense>> fetchAll(String userId);
  Future<RecurringExpense> insert(RecurringExpense expense);
  Future<RecurringExpense> update(RecurringExpense expense);
  Future<RecurringExpense> toggleActive(RecurringExpense expense);
  Future<void> delete(String id, {String? userId});
}

abstract interface class ISubscriptionRepository {
  Future<List<Subscription>> fetchAll(String userId);
  Future<Subscription> insert(Subscription sub);
  Future<Subscription> update(Subscription sub, {Money? previousAmount});
  Future<void> delete(String id, {String? userId});
}

abstract interface class IImportJobRepository {
  Future<List<ImportJob>> fetchAll(String userId);
  Future<ImportJob> insert(ImportJob job);
  Future<void> delete(String id);
}

abstract interface class IInsightRepository {
  Future<InsightData?> fetchInsight(String userId, DateTime month);
  Future<List<InsightData>> fetchRecentInsights(String userId, int count);
  Future<void> upsertInsight(InsightData data);
}

abstract interface class IAccountRepository {
  Future<List<Account>> fetchAll(String userId);
  Future<List<Account>> ensureDefaultAccounts(String userId);
  Future<Account> insert(Account account);
  Future<Account> update(Account account);
  Future<void> setArchived(String id, {required String userId, required bool isArchived});
}

abstract interface class IIncomeRepository {
  Future<List<Income>> fetchMonth({
    required String userId,
    required DateTime month,
  });
  Future<List<Income>> fetchAll({required String userId});
  Future<Income> insert(Income income);
  Future<Income> update(Income income);
  Future<void> delete(String id, {String? userId});
}
