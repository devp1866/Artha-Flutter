import '../../../core/utils/money.dart';

class RecurringExpense {
  final String id;
  final String userId;
  final String name;
  final String? categoryId;
  final Money amount;
  final String frequency; // 'monthly', 'yearly'
  final DateTime nextDate;
  final bool isActive;
  final DateTime createdAt;
  final String? updatedAt;

  const RecurringExpense({
    required this.id,
    required this.userId,
    required this.name,
    this.categoryId,
    required this.amount,
    required this.frequency,
    required this.nextDate,
    this.isActive = true,
    required this.createdAt,
    this.updatedAt,
  });

  factory RecurringExpense.fromMap(Map<String, dynamic> map) {
    final rawActive = map['is_active'];
    final active = switch (rawActive) {
      bool b => b,
      num n => n != 0,
      _ => true,
    };
    return RecurringExpense(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      categoryId: map['category_id'] as String?,
      amount: Money.fromMap(map),
      frequency: map['frequency'] as String,
      nextDate: DateTime.parse(map['next_date'] as String),
      isActive: active,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'category_id': categoryId,
      'amount_paise': amount.minorUnits,
      'frequency': frequency,
      'next_date': nextDate.toIso8601String().split('T').first,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt,
    };
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'user_id': userId,
      'name': name,
      'category_id': categoryId,
      'amount': amount.toDecimalString(),
      'frequency': frequency,
      'next_date': nextDate.toIso8601String().split('T').first,
      'is_active': isActive,
    };
  }

  RecurringExpense copyWith({
    String? id,
    String? userId,
    String? name,
    String? categoryId,
    bool clearCategoryId = false,
    Money? amount,
    String? frequency,
    DateTime? nextDate,
    bool? isActive,
    DateTime? createdAt,
    String? updatedAt,
  }) {
    return RecurringExpense(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      amount: amount ?? this.amount,
      frequency: frequency ?? this.frequency,
      nextDate: nextDate ?? this.nextDate,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
