class RecurringExpense {
  final String id;
  final String userId;
  final String name;
  final String? categoryId;
  final double amount;
  final String frequency; // 'monthly', 'yearly'
  final DateTime nextDate;
  final DateTime createdAt;

  const RecurringExpense({
    required this.id,
    required this.userId,
    required this.name,
    this.categoryId,
    required this.amount,
    required this.frequency,
    required this.nextDate,
    required this.createdAt,
  });

  factory RecurringExpense.fromMap(Map<String, dynamic> map) {
    return RecurringExpense(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      categoryId: map['category_id'] as String?,
      amount: (map['amount'] as num).toDouble(),
      frequency: map['frequency'] as String,
      nextDate: DateTime.parse(map['next_date'] as String),
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'category_id': categoryId,
      'amount': amount,
      'frequency': frequency,
      'next_date': nextDate.toIso8601String().split('T').first,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'user_id': userId,
      'name': name,
      'category_id': categoryId,
      'amount': amount,
      'frequency': frequency,
      'next_date': nextDate.toIso8601String().split('T').first,
    };
  }
}
