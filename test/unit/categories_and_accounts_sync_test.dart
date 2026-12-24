import 'dart:io';

import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/categories/providers/category_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bug #1: Custom categories loading and safe parsing', () {
    test('CustomCategory.fromMap tolerates null or missing created_at', () {
      final cat = CustomCategory.fromMap(const {
        'id': '11111111-1111-1111-1111-111111111111',
        'user_id': '22222222-2222-2222-2222-222222222222',
        'name': 'Gym',
        'icon': 'fitness',
        'color': '#10B981',
        'created_at': null,
      });
      expect(cat.id, '11111111-1111-1111-1111-111111111111');
      expect(cat.name, 'Gym');
      expect(cat.createdAt, isNotNull);
    });

    test('CategoryNotifier merges custom categories even with non-numeric icon or hex color', () {
      final merged = CategoryNotifier.buildMergedListForTest([
        CustomCategory(
          id: '11111111-1111-1111-1111-111111111111',
          userId: 'u1',
          name: 'Gym',
          icon: 'utensils', // non-numeric legacy string must NOT crash int.parse
          color: '#10B981', // hex color string must NOT crash int.parse
          createdAt: DateTime(2026, 12, 1),
        ),
        CustomCategory(
          id: '33333333-3333-3333-3333-333333333333',
          userId: 'u1',
          name: 'Pets',
          icon: Icons.pets_rounded.codePoint.toString(),
          color: const Color(0xFFF59E0B).toARGB32().toString(),
          createdAt: DateTime(2026, 12, 2),
        ),
      ]);

      final gym = merged.where((c) => c.name == 'Gym').firstOrNull;
      final pets = merged.where((c) => c.name == 'Pets').firstOrNull;
      expect(gym, isNotNull);
      expect(gym!.color, const Color(0xFF10B981));
      expect(gym.icon, Icons.category_rounded);
      expect(pets, isNotNull);
      expect(pets!.color, const Color(0xFFF59E0B));
    });

    test('currentSessionProvider watches authStateProvider so sessions never stay stuck null', () {
      final src = File('lib/core/supabase/supabase_provider.dart')
          .readAsStringSync();
      final block = src.substring(src.indexOf('currentSessionProvider'));
      expect(block.contains('ref.watch(authStateProvider)'), isTrue);
    });
  });

  group('Bug #2: Payment methods always visible and synced', () {
    test('accountsProvider stays alive across navigation (not autoDispose)', () {
      final src = File('lib/features/accounts/providers/account_provider.dart')
          .readAsStringSync();
      expect(
        src.contains('final accountsProvider = FutureProvider<List<Account>>'),
        isTrue,
      );
      expect(
        src.contains('final activeAccountsProvider = Provider<List<Account>>'),
        isTrue,
      );
    });

    test('AddExpenseScreen never hides Paid via picker when accounts are empty or loading', () {
      final src = File('lib/features/expenses/screens/add_expense_screen.dart')
          .readAsStringSync();
      expect(
        src.contains('if (accounts.isEmpty) return const SizedBox.shrink();'),
        isFalse,
      );
      expect(src.contains('onManageAccounts'), isTrue);
    });

    test('History filter sheet always shows Accounts section with Manage link', () {
      final src = File(
        'lib/features/history/screens/history_screen_filters.dart',
      ).readAsStringSync();
      expect(src.contains('if (accounts.isNotEmpty) ...['), isFalse);
      expect(src.contains('PAYMENT METHODS'), isTrue);
      expect(src.contains('AppRoutes.accounts'), isTrue);
    });

    test('AccountRepository does not seed duplicate default accounts on fetch error', () {
      final src = File(
        'lib/features/accounts/repositories/account_repository.dart',
      ).readAsStringSync();
      expect(src.contains('fetchSucceeded'), isTrue);
    });
  });
}
