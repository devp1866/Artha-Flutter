import 'package:artha/core/repositories/repository_interfaces.dart';
import 'package:artha/core/supabase/supabase_provider.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/theme/theme_provider.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/accounts/models/account.dart';
import 'package:artha/features/accounts/repositories/account_repository.dart';
import 'package:artha/features/accounts/screens/accounts_screen.dart';
import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/categories/providers/category_repository.dart';
import 'package:artha/features/demo/demo_mode_service.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/expenses/providers/expense_provider.dart';
import 'package:artha/features/expenses/widgets/fintech_keypad.dart';
import 'package:artha/features/history/providers/history_paginated_provider.dart';
import 'package:artha/features/history/screens/history_screen.dart';
import 'package:artha/features/tags/models/tag.dart';
import 'package:artha/features/tags/providers/tag_provider.dart';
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

class _FakeHistoryNotifier extends HistoryPaginatedNotifier {
  _FakeHistoryNotifier(super.ref, List<Expense> seeded) {
    state = HistoryPaginatedState(
      expenses: seeded,
      allFetched: true,
      isLoadingMore: false,
    );
  }

  @override
  Future<void> resetAndFetch() async {}

  @override
  Future<void> loadMore() async {}
}

class _FakeTagsNotifier extends TagsNotifier {
  @override
  Future<List<Tag>> build() async => const <Tag>[];
}

class _InMemoryAccountRepository implements IAccountRepository {
  final List<Account> items = [];
  bool shouldThrowOnInsert = false;

  @override
  Future<List<Account>> fetchAll(String userId) async => List.of(items);

  @override
  Future<List<Account>> ensureDefaultAccounts(String userId) async =>
      List.of(items);

  @override
  Future<Account> insert(Account account) async {
    if (shouldThrowOnInsert) {
      throw Exception('Simulated insert failure');
    }
    final created = account.id.isEmpty
        ? account.copyWith(id: 'acc-${items.length + 1}')
        : account;
    items.add(created);
    return created;
  }

  @override
  Future<Account> update(Account account) async {
    final idx = items.indexWhere((a) => a.id == account.id);
    if (idx >= 0) items[idx] = account;
    return account;
  }

  @override
  Future<void> setArchived(
    String id, {
    required String userId,
    required bool isArchived,
  }) async {}
}

List<Expense> _sampleExpenses() => [
      Expense(
        id: 'exp-1',
        userId: 'user-1',
        categoryId: 'food',
        amount: const Money.fromMinorUnits(12000),
        date: DateTime(2026, 12, 20),
        note: 'Lunch',
        createdAt: DateTime(2026, 12, 20),
      ),
      Expense(
        id: 'exp-2',
        userId: 'user-1',
        categoryId: 'food',
        amount: const Money.fromMinorUnits(8500),
        date: DateTime(2026, 12, 10),
        note: 'Coffee',
        createdAt: DateTime(2026, 12, 10),
      ),
      Expense(
        id: 'exp-3',
        userId: 'user-1',
        categoryId: 'transport',
        amount: const Money.fromMinorUnits(4500),
        date: DateTime(2026, 11, 18),
        note: 'Metro',
        createdAt: DateTime(2026, 11, 18),
      ),
    ];

void main() {
  testWidgets(
    'HistoryScreen renders expanded and collapsed month headers and rows without border assertions',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app_currency_code': 'INR'});
      final prefs = await SharedPreferences.getInstance();
      final expenses = _sampleExpenses();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            currentSessionProvider.overrideWithValue(null),
            categoryRepositoryProvider.overrideWithValue(_NoopCategoryRepository()),
            tagsProvider.overrideWith(_FakeTagsNotifier.new),
            historyPaginatedProvider.overrideWith(
              (ref) => _FakeHistoryNotifier(ref, expenses),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(brightness: Brightness.dark),
            home: const HistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Collect ALL exceptions thrown during initial render (expanded Dec 2026 + collapsed Nov 2026).
      final exceptions = <Object>[];
      Object? err;
      while ((err = tester.takeException()) != null) {
        exceptions.add(err!);
      }
      expect(exceptions, isEmpty);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);

      // Expand November 2026 and verify no exceptions & both month titles visible.
      await tester.tap(find.text('November 2026'));
      await tester.pumpAndSettle();

      while ((err = tester.takeException()) != null) {
        exceptions.add(err!);
      }
      expect(exceptions, isEmpty);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Metro'), findsOneWidget);

      // Collapse December 2026 and verify November stays expanded with no exceptions.
      await tester.tap(find.text('December 2026'));
      await tester.pumpAndSettle();

      while ((err = tester.takeException()) != null) {
        exceptions.add(err!);
      }
      expect(exceptions, isEmpty);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'FintechCalculatorSheet renders without borderRadius uniform color assertion',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildTheme(brightness: Brightness.dark),
          home: Scaffold(
            body: FintechCalculatorSheet(
              initialValue: '100',
              currencyCode: 'INR',
              onApply: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exceptions = <Object>[];
      Object? err;
      while ((err = tester.takeException()) != null) {
        exceptions.add(err!);
      }
      expect(exceptions, isEmpty);
    },
  );

  testWidgets(
    'AccountsScreen New Account FAB uses pill shape (not CircleBorder) and saves in demo mode',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app_currency_code': 'INR'});
      final prefs = await SharedPreferences.getInstance();
      final repo = _InMemoryAccountRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            demoModeActiveProvider.overrideWith((ref) => true),
            currentSessionProvider.overrideWithValue(null),
            accountRepositoryProvider.overrideWithValue(repo),
            monthlyExpensesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(brightness: Brightness.dark),
            home: const AccountsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fab = tester.widget<FloatingActionButton>(
        find.byType(FloatingActionButton),
      );
      // Effective shape must NOT be CircleBorder (which clips the extended label).
      final effectiveShape = fab.shape ??
          Theme.of(tester.element(find.byType(FloatingActionButton)))
              .floatingActionButtonTheme
              .shape;
      expect(effectiveShape, isNot(isA<CircleBorder>()));

      // Tap New Account, try saving empty name -> inline validation error.
      await tester.tap(find.text('New Account'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter an account name'), findsOneWidget);
      expect(repo.items, isEmpty);

      // Add one in demo mode.
      await tester.enterText(find.byType(TextField), 'HDFC Credit');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repo.items.length, 1);
      expect(repo.items.first.name, 'HDFC Credit');
      expect(repo.items.first.userId, demoUserId);

      // Repository failure surfaces a SnackBar instead of silently failing.
      repo.shouldThrowOnInsert = true;
      await tester.tap(find.text('New Account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Wallet X');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save account:'), findsOneWidget);
    },
  );
}
