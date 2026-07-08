/// Domain model for a budget row.
class Budget {
  final String id;
  final String userId;
  final int year;
  final int month;
  final String? categoryId; // null = overall monthly budget
  final double amount;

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
      amount: (map['amount'] as num).toDouble(),
    );
  }
}
