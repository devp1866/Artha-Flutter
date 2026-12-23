part of 'artha_local_db.dart';

String _yearMonthOf(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}';

Map<String, Object?> _expenseToRow(Expense e) => {
      'id': e.id,
      'user_id': e.userId,
      'category_id': e.categoryId,
      'amount': e.amount.minorUnits,
      'expense_date': e.date.toIso8601String(),
      'year_month': _yearMonthOf(e.date),
      'note': e.note,
      'import_job_id': e.importJobId,
      'account_id': e.accountId,
      'created_at': e.createdAt.toIso8601String(),
      'updated_at': e.updatedAt,
      'tags_json': jsonEncode(e.tags.map((t) => t.toMap()).toList()),
    };

Expense _expenseFromRow(Map<String, Object?> row) {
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
    accountId: row['account_id'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String),
    updatedAt: row['updated_at'] as String?,
    tags: decodedTags
        .map((t) => Tag.fromMap(Map<String, dynamic>.from(t as Map)))
        .toList(),
  );
}

Map<String, Object?> _ledgerPersonToRow(LedgerPerson pItem) => {
      'id': pItem.id,
      'user_id': pItem.userId,
      'name': pItem.name,
      'created_at': pItem.createdAt.toIso8601String(),
      'updated_at': pItem.updatedAt,
    };

LedgerPerson _ledgerPersonFromRow(Map<String, Object?> row) => LedgerPerson(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: row['updated_at'] as String?,
    );

Map<String, Object?> _ledgerEntryToRow(LedgerEntry e) => {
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

LedgerEntry _ledgerEntryFromRow(Map<String, Object?> row) => LedgerEntry(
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

Map<String, Object?> _customCategoryToRow(CustomCategory c) => {
      'id': c.id,
      'user_id': c.userId,
      'name': c.name,
      'icon': c.icon,
      'color': c.color,
      'created_at': c.createdAt.toIso8601String(),
      'updated_at': c.updatedAt,
    };

CustomCategory _customCategoryFromRow(Map<String, Object?> row) =>
    CustomCategory(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      icon: row['icon'] as String?,
      color: row['color'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: row['updated_at'] as String?,
    );

Map<String, Object?> _tagToRow(Tag t) => {
      'id': t.id,
      'user_id': t.userId,
      'name': t.name,
      'color': t.color,
      'updated_at': t.updatedAt,
    };

Tag _tagFromRow(Map<String, Object?> row) => Tag(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      color: row['color'] as String?,
      updatedAt: row['updated_at'] as String?,
    );

Map<String, Object?> _recurringToRow(RecurringExpense r) => {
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

RecurringExpense _recurringFromRow(Map<String, Object?> row) =>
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

Map<String, Object?> _subscriptionToRow(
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

Subscription _subscriptionFromRow(Map<String, Object?> row) => Subscription(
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

Map<String, Object?> _accountToRow(Account a) => {
      'id': a.id,
      'user_id': a.userId,
      'name': a.name,
      'type': a.type.name,
      'is_archived': a.isArchived ? 1 : 0,
      'created_at': a.createdAt.toIso8601String(),
      'updated_at': a.updatedAt,
    };

Account _accountFromRow(Map<String, Object?> row) => Account(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      type: AccountType.fromDbString(row['type'] as String?),
      isArchived: ((row['is_archived'] as num?) ?? 0) == 1,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: row['updated_at'] as String?,
    );

Map<String, Object?> _incomeToRow(Income i) => {
      'id': i.id,
      'user_id': i.userId,
      'amount': i.amount.minorUnits,
      'source': i.source,
      'account_id': i.accountId,
      'income_date': i.date.toIso8601String(),
      'year_month': _yearMonthOf(i.date),
      'note': i.note,
      'created_at': i.createdAt.toIso8601String(),
      'updated_at': i.updatedAt,
    };

Income _incomeFromRow(Map<String, Object?> row) => Income(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      amount: Money.fromMinorUnits((row['amount'] as num).toInt()),
      source: row['source'] as String,
      accountId: row['account_id'] as String?,
      date: DateTime.parse(row['income_date'] as String),
      note: row['note'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: row['updated_at'] as String?,
    );
