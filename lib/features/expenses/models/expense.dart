import 'package:intl/intl.dart';
import '../../../core/utils/money.dart';
import '../../tags/models/tag.dart';

/// Domain model for a single expense row.
class Expense {
  final String id;
  final String userId;
  final String categoryId;
  final Money amount;
  final DateTime date;
  final String? note;
  final String? importJobId;
  final String? accountId;
  final DateTime createdAt;
  final String? updatedAt;
  final List<Tag> tags;

  const Expense({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.amount,
    required this.date,
    this.note,
    this.importJobId,
    this.accountId,
    required this.createdAt,
    this.updatedAt,
    this.tags = const [],
  });

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      categoryId: map['category_id'] as String,
      amount: Money.tryFromMap(map) ?? Money.zero,
      date: DateTime.parse(map['expense_date'] as String),
      note: map['note'] as String?,
      importJobId: map['import_job_id'] as String?,
      accountId: map['account_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] as String?,
      tags: (map['tags'] as List?)?.map((t) => Tag.fromMap(t)).toList() ?? [],
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'user_id': userId,
      'category_id': categoryId,
      'amount': amount.toDecimalString(),
      'expense_date': DateFormat('yyyy-MM-dd').format(date),
      'note': note,
      if (importJobId != null) 'import_job_id': importJobId,
      if (accountId != null) 'account_id': accountId,
    };
    if (id.isNotEmpty) {
      map['id'] = id;
    }
    return map;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'category_id': categoryId,
      'amount_paise': amount.minorUnits,
      'expense_date': date.toIso8601String(),
      'note': note,
      if (importJobId != null) 'import_job_id': importJobId,
      if (accountId != null) 'account_id': accountId,
      'created_at': createdAt.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt,
      'tags': tags.map((t) => t.toMap()).toList(),
    };
  }

  Expense copyWith({
    String? id,
    String? userId,
    String? categoryId,
    Money? amount,
    DateTime? date,
    String? note,
    String? importJobId,
    String? accountId,
    bool clearAccountId = false,
    DateTime? createdAt,
    String? updatedAt,
    List<Tag>? tags,
  }) {
    return Expense(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      note: note ?? this.note,
      importJobId: importJobId ?? this.importJobId,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tags: tags ?? this.tags,
    );
  }
}
