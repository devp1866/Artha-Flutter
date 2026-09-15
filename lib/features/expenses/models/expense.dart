import 'package:intl/intl.dart';
import '../../tags/models/tag.dart';

/// Domain model for a single expense row.
class Expense {
  final String id;
  final String userId;
  final String categoryId;
  final double amount;
  final DateTime date;
  final String? note;
  final String? importJobId;
  final DateTime createdAt;
  final List<Tag> tags;

  const Expense({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.amount,
    required this.date,
    this.note,
    this.importJobId,
    required this.createdAt,
    this.tags = const [],
  });

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      categoryId: map['category_id'] as String,
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.parse(map['expense_date'] as String),
      note: map['note'] as String?,
      importJobId: map['import_job_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      tags: (map['tags'] as List?)?.map((t) => Tag.fromMap(t)).toList() ?? [],
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'user_id': userId,
      'category_id': categoryId,
      'amount': amount,
      'expense_date': DateFormat('yyyy-MM-dd').format(date),
      'note': note,
      if (importJobId != null) 'import_job_id': importJobId,
    };
    if (id.isNotEmpty) {
      map['id'] = id;
    }
    return map;
  }

  Expense copyWith({
    String? categoryId,
    double? amount,
    DateTime? date,
    String? note,
    List<Tag>? tags,
  }) {
    return Expense(
      id: id,
      userId: userId,
      categoryId: categoryId ?? this.categoryId,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      note: note ?? this.note,
      createdAt: createdAt,
      tags: tags ?? this.tags,
    );
  }
}
