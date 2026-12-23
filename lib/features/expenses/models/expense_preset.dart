import '../../../core/utils/money.dart';

class ExpensePreset {
  final String id;
  final String title;
  final Money amount;
  final String categoryId;
  final List<String> tags;
  final bool isCustom;
  final int usageCount;

  const ExpensePreset({
    required this.id,
    required this.title,
    required this.amount,
    required this.categoryId,
    this.tags = const [],
    this.isCustom = false,
    this.usageCount = 0,
  });

  ExpensePreset copyWith({
    String? id,
    String? title,
    Money? amount,
    String? categoryId,
    List<String>? tags,
    bool? isCustom,
    int? usageCount,
  }) {
    return ExpensePreset(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      tags: tags ?? this.tags,
      isCustom: isCustom ?? this.isCustom,
      usageCount: usageCount ?? this.usageCount,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'amount_paise': amount.minorUnits,
    'categoryId': categoryId,
    'tags': tags,
    'isCustom': isCustom,
    'usageCount': usageCount,
  };

  factory ExpensePreset.fromMap(Map<String, dynamic> map) => ExpensePreset(
    id: map['id'] as String,
    title: map['title'] as String,
    amount: Money.fromMap(map),
    categoryId: map['categoryId'] as String,
    tags: (map['tags'] as List?)?.cast<String>() ?? const [],
    isCustom: map['isCustom'] as bool? ?? false,
    usageCount: map['usageCount'] as int? ?? 0,
  );
}
