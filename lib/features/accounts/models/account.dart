import 'package:flutter/material.dart';

/// Supported payment method / account categories (no balances or bank linking).
enum AccountType {
  cash,
  upi,
  bank,
  card,
  wallet;

  String get label => switch (this) {
        AccountType.cash => 'Cash',
        AccountType.upi => 'UPI',
        AccountType.bank => 'Bank',
        AccountType.card => 'Card',
        AccountType.wallet => 'Wallet',
      };

  IconData get icon => switch (this) {
        AccountType.cash => Icons.payments_outlined,
        AccountType.upi => Icons.qr_code_2_rounded,
        AccountType.bank => Icons.account_balance_outlined,
        AccountType.card => Icons.credit_card_outlined,
        AccountType.wallet => Icons.account_balance_wallet_outlined,
      };

  static AccountType fromDbString(String? raw) {
    final lower = (raw ?? 'cash').toLowerCase();
    return AccountType.values.firstWhere(
      (t) => t.name == lower,
      orElse: () => AccountType.cash,
    );
  }
}

/// Domain model for a user-owned payment method / account.
class Account {
  final String id;
  final String userId;
  final String name;
  final AccountType type;
  final bool isArchived;
  final DateTime createdAt;
  final String? updatedAt;

  const Account({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    this.isArchived = false,
    required this.createdAt,
    this.updatedAt,
  });

  factory Account.fromMap(Map<String, dynamic> map) => Account(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        name: map['name'] as String,
        type: AccountType.fromDbString(map['type'] as String?),
        isArchived: (map['is_archived'] as bool?) ??
            ((map['is_archived'] as num?) == 1),
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: map['updated_at'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'type': type.name,
        'is_archived': isArchived,
        'created_at': createdAt.toIso8601String(),
        if (updatedAt != null) 'updated_at': updatedAt,
      };

  Map<String, dynamic> toInsertMap() => {
        if (id.isNotEmpty) 'id': id,
        'user_id': userId,
        'name': name.trim(),
        'type': type.name,
        'is_archived': isArchived,
      };

  Account copyWith({
    String? id,
    String? userId,
    String? name,
    AccountType? type,
    bool? isArchived,
    DateTime? createdAt,
    String? updatedAt,
  }) =>
      Account(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        name: name ?? this.name,
        type: type ?? this.type,
        isArchived: isArchived ?? this.isArchived,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
