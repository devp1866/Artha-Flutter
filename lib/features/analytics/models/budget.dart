import '../../../core/utils/money.dart';

/// Domain model for a budget row.
class Budget {
  final String id;
  final String userId;
  final int year;
  final int month;
  final String? categoryId; // null = overall monthly budget
  final Money amount;

  const Budget({
    required this.id,
    required this.userId,
    required this.year,
    required this.month,
    this.categoryId,
    required this.amount,
  });

  factory Budget.fromMap(Map<String, dynamic> map) {
    return Budget(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      year: map['year'] as int,
      month: map['month'] as int,
      categoryId: map['category_id'] as String?,
      amount: Money.fromMap(map),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'year': year,
        'month': month,
        'category_id': categoryId,
        'amount_paise': amount.minorUnits,
      };

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'year': year,
        'month': month,
        'category_id': categoryId,
        'amount': amount.toDecimalString(),
      };

  Budget copyWith({
    String? id,
    String? userId,
    int? year,
    int? month,
    String? categoryId,
    Money? amount,
  }) {
    return Budget(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      year: year ?? this.year,
      month: month ?? this.month,
      categoryId: categoryId ?? this.categoryId,
      amount: amount ?? this.amount,
    );
  }
}
