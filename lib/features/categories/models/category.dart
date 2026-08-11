import 'package:flutter/material.dart';

class CustomCategory {
  final String id;
  final String userId;
  final String name;
  final String? icon; // store as codePoint string or name, let's use codePoint string
  final String? color;
  final DateTime createdAt;

  const CustomCategory({
    required this.id,
    required this.userId,
    required this.name,
    this.icon,
    this.color,
    required this.createdAt,
  });

  factory CustomCategory.fromMap(Map<String, dynamic> map) {
    return CustomCategory(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      icon: map['icon'] as String?,
      color: map['color'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'user_id': userId,
      'name': name,
      'icon': icon,
      'color': color,
    };
  }
}
