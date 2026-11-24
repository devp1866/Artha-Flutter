import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Premium Samsung One UI & iOS Contacts style monogram avatar.
/// Uses a deterministic gradient based on the contact name's hash
/// and displays bold, crisp initials with a subtle metallic ring.
class MonogramAvatar extends StatelessWidget {
  final String name;
  final double radius;
  final double fontSize;

  const MonogramAvatar({
    super.key,
    required this.name,
    this.radius = 22,
    this.fontSize = 15,
  });

  static const List<List<Color>> _gradientPalettes = [
    [Color(0xFF6366F1), Color(0xFF4F46E5)], // Indigo
    [Color(0xFF8B5CF6), Color(0xFF6D28D9)], // Purple
    [Color(0xFFEC4899), Color(0xFFBE185D)], // Pink
    [Color(0xFFF43F5E), Color(0xFFBE123C)], // Rose
    [Color(0xFFF97316), Color(0xFFC2410C)], // Orange
    [Color(0xFFEAB308), Color(0xFFA16207)], // Amber
    [Color(0xFF10B981), Color(0xFF047857)], // Emerald
    [Color(0xFF06B6D4), Color(0xFF0E7490)], // Cyan
    [Color(0xFF3B82F6), Color(0xFF1D4ED8)], // Blue
    [Color(0xFF14B8A6), Color(0xFF0F766E)], // Teal
  ];

  String get _initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '🧑';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      final first = parts[0].isNotEmpty ? parts[0][0] : '';
      final second = parts[1].isNotEmpty ? parts[1][0] : '';
      final combined = '$first$second'.toUpperCase();
      if (combined.isNotEmpty) return combined;
    }
    return trimmed.substring(0, math.min(2, trimmed.length)).toUpperCase();
  }

  List<Color> get _palette {
    if (name.isEmpty) return _gradientPalettes.first;
    final hash = name.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _gradientPalettes[hash % _gradientPalettes.length];
  }

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    final size = radius * 2;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.first.withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
      ),
      child: Center(
        child: Text(
          _initials,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}
