import '../../../core/utils/money.dart';

enum LedgerDirection {
  owedToMe,  // They owe me — displayed in teal (secondaryContainer)
  iOwe;      // I owe them — displayed in violet (tertiaryContainer)

  static LedgerDirection fromString(String s) =>
      s == 'gave' ? owedToMe : iOwe;

  String toDbString() => this == owedToMe ? 'gave' : 'received';
}

class LedgerEntry {
  final String id;
  final String userId;
  final String personId;
  final Money amount;
  final LedgerDirection direction;
  final String? note;
  final DateTime date;
  final bool isSettled;
  final DateTime createdAt;
  final String? updatedAt;

  const LedgerEntry({
    required this.id,
    required this.userId,
    required this.personId,
    required this.amount,
    required this.direction,
    this.note,
    required this.date,
    this.isSettled = false,
    required this.createdAt,
    this.updatedAt,
  });

  factory LedgerEntry.fromMap(Map<String, dynamic> map) {
    return LedgerEntry(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      personId: map['person_id'] as String,
      amount: Money.fromMap(map),
      direction: LedgerDirection.fromString(map['direction'] as String),
      note: map['note'] as String?,
      date: DateTime.parse(map['entry_date'] as String),
      isSettled: (map['is_settled'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'person_id': personId,
        'amount': amount.toDecimalString(),
        'direction': direction.toDbString(),
        'note': note,
        'entry_date': date.toIso8601String().split('T').first,
        'is_settled': isSettled,
      };

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'person_id': personId,
        'amount_paise': amount.minorUnits,
        'direction': direction.toDbString(),
        'note': note,
        'entry_date': date.toIso8601String(),
        'is_settled': isSettled,
        'created_at': createdAt.toIso8601String(),
        if (updatedAt != null) 'updated_at': updatedAt,
      };

  LedgerEntry copyWith({
    String? id,
    String? userId,
    String? personId,
    Money? amount,
    LedgerDirection? direction,
    String? note,
    DateTime? date,
    bool? isSettled,
    DateTime? createdAt,
    String? updatedAt,
  }) =>
      LedgerEntry(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        personId: personId ?? this.personId,
        amount: amount ?? this.amount,
        direction: direction ?? this.direction,
        note: note ?? this.note,
        date: date ?? this.date,
        isSettled: isSettled ?? this.isSettled,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
