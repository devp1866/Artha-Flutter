class LedgerPerson {
  final String id;
  final String userId;
  final String name;
  final DateTime createdAt;

  const LedgerPerson({
    required this.id,
    required this.userId,
    required this.name,
    required this.createdAt,
  });

  String get avatarEmoji {
    if (name.isEmpty) return '🧑';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, 1).toUpperCase();
  }

  String get avatarInitials => avatarEmoji;

  factory LedgerPerson.fromMap(Map<String, dynamic> map) {
    return LedgerPerson(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'name': name,
      };

  LedgerPerson copyWith({
    String? name,
  }) =>
      LedgerPerson(
        id: id,
        userId: userId,
        name: name ?? this.name,
        createdAt: createdAt,
      );
}
