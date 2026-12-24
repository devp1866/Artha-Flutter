import 'dart:io';

import 'package:artha/core/repositories/repository_interfaces.dart';
import 'package:artha/core/supabase/supabase_provider.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/theme/theme_provider.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/categories/providers/category_repository.dart';
import 'package:artha/features/history/providers/catch_up_provider.dart';
import 'package:artha/features/history/screens/catch_up_screen.dart';
import 'package:artha/features/insights/models/insight_data.dart';
import 'package:artha/features/insights/screens/widgets/spending_patterns_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopCategoryRepository implements ICategoryRepository {
  @override
  Future<List<CustomCategory>> fetchAll(String userId) async => const [];

  @override
  Future<CustomCategory> upsert(CustomCategory category) async => category;

  @override
  Future<CustomCategory> saveCategory(CustomCategory category) async =>
      category;

  @override
  Future<void> deleteCategory(String categoryId, String userId) async {}
}

void main() {
  testWidgets(
    '#2 SpendingPatternsGrid formats Money averageExpenseAmount without NoSuchMethodError',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app_currency_code': 'INR'});
      final prefs = await SharedPreferences.getInstance();

      const patterns = SpendingPatterns(
        highestSpendingDayOfWeek: 5,
        perDayAverages: {},
        mostFrequentCategoryId: 'food',
        averageExpenseAmount: Money.fromMinorUnits(45075),
        totalTransactionCount: 12,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            currentSessionProvider.overrideWithValue(null),
            categoryRepositoryProvider.overrideWithValue(_NoopCategoryRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(brightness: Brightness.dark),
            home: const Scaffold(
              body: SpendingPatternsGrid(patterns: patterns),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('₹450.75'), findsOneWidget);
      expect(find.text('Friday'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
    },
  );

  testWidgets(
    '#7 CatchUpScreen does not overflow vertically when keyboard is open',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app_currency_code': 'INR'});
      final prefs = await SharedPreferences.getInstance();

      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            currentSessionProvider.overrideWithValue(null),
            categoryRepositoryProvider.overrideWithValue(_NoopCategoryRepository()),
            expensesForDateProvider.overrideWith((ref, _) => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(brightness: Brightness.dark),
            home: const CatchUpScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  group('UI & UX fixes static checks (#3, #4, #5, #6, #7)', () {
    test('#3 Quick Add top bar button and sheet are removed', () {
      final home =
          File('lib/features/home/screens/home_screen.dart').readAsStringSync();
      expect(home.contains('QuickAddSheet'), isFalse);
      expect(home.contains('Quick Add Expense'), isFalse);
      expect(
        File('lib/features/expenses/screens/quick_add_sheet.dart').existsSync(),
        isFalse,
      );
    });

    test('#4 History uses yyyy-MM keys, ValueKeys, and pinned month headers', () {
      final actions = File(
        'lib/features/history/screens/history_screen_actions.dart',
      ).readAsStringSync();
      expect(actions.contains('SliverMainAxisGroup'), isTrue);
      expect(actions.contains('SliverPersistentHeader'), isTrue);
      expect(actions.contains('ValueKey('), isTrue);
      expect(actions.contains('grouped[i].key'), isTrue);
    });

    test('#5 Paid via uses styled AccountPickerField instead of raw DropdownButtonFormField', () {
      expect(
        File('lib/features/accounts/widgets/account_picker_field.dart')
            .existsSync(),
        isTrue,
      );
      final addExpense = File(
        'lib/features/expenses/screens/add_expense_screen.dart',
      ).readAsStringSync();
      expect(addExpense.contains('AccountPickerField'), isTrue);
      expect(addExpense.contains('DropdownButtonFormField<String?>'), isFalse);
      final incomes = File(
        'lib/features/incomes/screens/incomes_screen.dart',
      ).readAsStringSync();
      expect(incomes.contains('AccountPickerField'), isTrue);
      expect(incomes.contains('DropdownButtonFormField<String?>'), isFalse);
    });

    test('#6 History filters use compact sheet trigger instead of permanent multi-row stack', () {
      final filters = File(
        'lib/features/history/screens/history_screen_filters.dart',
      ).readAsStringSync();
      expect(filters.contains('_showFiltersSheet'), isTrue);
      expect(filters.contains('Filters'), isTrue);
    });

    test('#7 Keyboard-facing bottom sheets wrap content in SingleChildScrollView', () {
      for (final path in [
        'lib/features/incomes/screens/incomes_screen.dart',
        'lib/features/ledger/screens/person_detail_payment_sheet.dart',
        'lib/features/expenses/widgets/quick_preset_strip.dart',
      ]) {
        final src = File(path).readAsStringSync();
        expect(
          src.contains('SingleChildScrollView('),
          isTrue,
          reason: '$path must wrap modal form in SingleChildScrollView',
        );
      }
    });
  });
}
