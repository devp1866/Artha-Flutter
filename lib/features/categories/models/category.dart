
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
      id: map['id'].toString(),
      userId: map['user_id'].toString(),
      name: (map['name'] ?? '').toString(),
      icon: map['icon']?.toString(),
      color: map['color']?.toString(),
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '') ??
              DateTime.now(),
      updatedAt: map['updated_at']?.toString(),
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
