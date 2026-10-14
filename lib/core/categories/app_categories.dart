import 'package:flutter/material.dart';

/// Hardcoded expense categories (no categories table needed).
/// Each maps to a Material icon and a design-token color.
class AppCategory {
  final String id;
  final String name;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const AppCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.bgColor,
  });
}

abstract final class AppCategories {
  static const List<AppCategory> all = [
    AppCategory(
      id: 'food',
      name: 'Food',
      icon: Icons.restaurant_rounded,
      color: Color(0xFF4F46E5),       // primary-container
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'transport',
      name: 'Transport',
      icon: Icons.directions_car_rounded,
      color: Color(0xFF6BD8CB),       // secondary (teal)
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'shopping',
      name: 'Shopping',
      icon: Icons.local_mall_rounded,
      color: Color(0xFFD0BCFF),       // tertiary (purple)
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'bills',
      name: 'Bills',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFFFFB4AB),       // error (salmon)
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'health',
      name: 'Health',
      icon: Icons.medical_services_rounded,
      color: Color(0xFF29A195),       // secondary-container
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'entertainment',
      name: 'Entertainment',
      icon: Icons.movie_rounded,
      color: Color(0xFFC3C0FF),       // primary
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'groceries',
      name: 'Groceries',
      icon: Icons.shopping_cart_rounded,
      color: Color(0xFF6BD8CB),
      bgColor: Color(0xFF1F1F28),
    ),
    AppCategory(
      id: 'other',
      name: 'Other',
      icon: Icons.category_rounded,
      color: Color(0xFF918FA1),       // outline
      bgColor: Color(0xFF1F1F28),
    ),
  ];

  static AppCategory byId(String id) {
    final search = id.trim().toLowerCase();
    final match = all.firstWhere((c) => c.id.toLowerCase() == search || c.name.toLowerCase() == search, orElse: () => customFallback(id));
    return match;
  }

  /// Builds an ad-hoc category for custom user-defined labels.
  static AppCategory customFallback(String label) {
    // Detect raw UUIDs — don't show them as category names
    final uuidRegex = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    final displayName = uuidRegex.hasMatch(label.trim())
        ? 'Custom' // Still loading from DB
        : (label.isEmpty ? 'Other' : label);
    return AppCategory(
      id: label,
      name: displayName,
      icon: Icons.category_rounded,
      color: const Color(0xFF918FA1),
      bgColor: const Color(0xFF1F1F28),
    );
  }
}
