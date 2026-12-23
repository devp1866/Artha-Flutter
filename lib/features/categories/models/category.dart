
class CustomCategory {
  final String id;
  final String userId;
  final String name;
  final String? icon; // store as codePoint string or name, let's use codePoint string
  final String? color;
  final DateTime createdAt;
  final String? updatedAt;

  const CustomCategory({
    required this.id,
    required this.userId,
    required this.name,
    this.icon,
    this.color,
    required this.createdAt,
    this.updatedAt,
  });

  factory CustomCategory.fromMap(Map<String, dynamic> map) {
    return CustomCategory(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      icon: map['icon'] as String?,
      color: map['color'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'user_id': userId,
      'name': name,
      'icon': icon,
      'color': color,
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'icon': icon,
      'color': color,
      'created_at': createdAt.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt,
    };
  }

  CustomCategory copyWith({
    String? id,
    String? userId,
    String? name,
    String? icon,
    String? color,
    DateTime? createdAt,
    String? updatedAt,
  }) {
    return CustomCategory(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
