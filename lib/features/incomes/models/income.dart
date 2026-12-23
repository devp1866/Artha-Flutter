import 'package:intl/intl.dart';

import '../../../core/utils/money.dart';

/// Domain model for an income entry (always strictly positive [Money]).
/// Ledger repayments from friends must NOT be recorded as income.
class Income {
  final String id;
  final String userId;
  final Money amount;
  final String source;
  final String? accountId;
  final DateTime date;
  final String? note;
  final DateTime createdAt;
  final String? updatedAt;

  const Income({
    required this.id,
    required this.userId,
    required this.amount,
    required this.source,
    this.accountId,
    required this.date,
    this.note,
    required this.createdAt,
    this.updatedAt,
  });

  factory Income.fromMap(Map<String, dynamic> map) => Income(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        amount: Money.tryFromMap(map) ?? Money.zero,
        source: map['source'] as String? ?? 'Income',
        accountId: map['account_id'] as String?,
        date: DateTime.parse(map['income_date'] as String),
        note: map['note'] as String?,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: map['updated_at'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'amount_paise': amount.minorUnits,
        'source': source,
        if (accountId != null) 'account_id': accountId,
        'income_date': date.toIso8601String(),
        'note': note,
        'created_at': createdAt.toIso8601String(),
        if (updatedAt != null) 'updated_at': updatedAt,
      };

  Map<String, dynamic> toInsertMap() => {
        if (id.isNotEmpty) 'id': id,
        'user_id': userId,
        'amount': amount.toDecimalString(),
        'source': source.trim(),
        'account_id': accountId,
        'income_date': DateFormat('yyyy-MM-dd').format(date),
        'note': note,
      };

  Income copyWith({
    String? id,
    String? userId,
    Money? amount,
    String? source,
    String? accountId,
    bool clearAccountId = false,
    DateTime? date,
    String? note,
    DateTime? createdAt,
    String? updatedAt,
  }) =>
      Income(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        amount: amount ?? this.amount,
        source: source ?? this.source,
        accountId: clearAccountId ? null : (accountId ?? this.accountId),
        date: date ?? this.date,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
