class LedgerReminder {
  final String id;
  final String userId;
  final String? entryId;
  final String? personId;
  final String title;
  final DateTime remindAt;
  final bool isDone;
  final DateTime createdAt;

  // Toggle this to true when you want push notifications enabled.
  // Currently in-app only.
  static const bool pushNotificationsEnabled = false;

  const LedgerReminder({
    required this.id,
    required this.userId,
    this.entryId,
    this.personId,
    required this.title,
    required this.remindAt,
    this.isDone = false,
    required this.createdAt,
  });

  bool get isOverdue => !isDone && remindAt.isBefore(DateTime.now());

  factory LedgerReminder.fromMap(Map<String, dynamic> map) {
    return LedgerReminder(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      entryId: map['entry_id'] as String?,
      personId: map['person_id'] as String?,
      title: map['title'] as String,
      remindAt: DateTime.parse(map['remind_at'] as String),
      isDone: (map['is_done'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'entry_id': entryId,
        'person_id': personId,
        'title': title,
        'remind_at': remindAt.toIso8601String(),
        'is_done': isDone,
      };

  LedgerReminder copyWith({bool? isDone}) => LedgerReminder(
        id: id,
        userId: userId,
        entryId: entryId,
        personId: personId,
        title: title,
        remindAt: remindAt,
        isDone: isDone ?? this.isDone,
        createdAt: createdAt,
      );
}
