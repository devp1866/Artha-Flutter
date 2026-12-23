import 'package:artha/core/repositories/repository_interfaces.dart';
import 'package:artha/core/supabase/supabase_provider.dart';
import 'package:artha/core/theme/app_theme.dart';
import 'package:artha/core/theme/theme_provider.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/core/widgets/app_error_view.dart';
import 'package:artha/features/analytics/models/budget.dart';
import 'package:artha/features/analytics/providers/budget_provider.dart';
import 'package:artha/features/categories/models/category.dart';
import 'package:artha/features/categories/providers/category_repository.dart';
import 'package:artha/features/settings/screens/add_budget_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  final User? _user;
  _FakeGoTrueClient(this._user);

  @override
  User? get currentUser => _user;

  @override
  Session? get currentSession => null;
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  final _FakeGoTrueClient _auth;
  _FakeSupabaseClient(User? user) : _auth = _FakeGoTrueClient(user);

  @override
  GoTrueClient get auth => _auth;
}

class _FakeBudgetRepository implements IBudgetRepository {
  final List<Budget> inserted = [];

  @override
  Future<List<Budget>> fetchForMonth({
    required String userId,
    required int year,
    required int month,
  }) async =>
      const [];

  @override
  Future<List<Budget>> fetchAll(String userId) async => inserted;

  @override
  Future<void> insertBudget(Budget b) async {
    inserted.add(b);
  }

  @override
  Future<void> updateBudget(Budget b) async {}

  @override
  Future<void> deleteBudget(String id) async {}

  @override
  Future<int> copyBudgetsFromMonth({
    required String userId,
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  }) async =>
      0;
}

class _FakeCategoryRepository implements ICategoryRepository {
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
  const testUser = User(
    id: 'test-user-1',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00.000Z',
  );

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('AppTheme light and dark render AppErrorView and invoke retry', (
    tester,
  ) async {
    var retried = false;

    for (final theme in [
      AppTheme.buildTheme(brightness: Brightness.dark),
      AppTheme.buildTheme(brightness: Brightness.light),
    ]) {
      retried = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: AppErrorView(
              message: 'Could not sync offline changes.',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(find.text('Could not sync offline changes.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retried, isTrue);
    }
  });

  testWidgets('AddBudgetScreen validates empty and invalid amounts', (
    tester,
  ) async {
    final fakeBudgetRepo = _FakeBudgetRepository();
    final router = GoRouter(
      initialLocation: '/add-budget',
      routes: [
        GoRoute(
          path: '/add-budget',
          builder: (_, __) => const AddBudgetScreen(),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, __) => const Scaffold(body: Text('Settings Home')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentSessionProvider.overrideWithValue(null),
          supabaseClientProvider
              .overrideWithValue(_FakeSupabaseClient(testUser)),
          categoryRepositoryProvider
              .overrideWithValue(_FakeCategoryRepository()),
          budgetRepositoryProvider.overrideWithValue(fakeBudgetRepo),
        ],
        child: MaterialApp.router(
          theme: AppTheme.buildTheme(brightness: Brightness.dark),
          routerConfig: router,
        ),
      ),
    );

    await tester.tap(find.text('Save Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter an amount'), findsOneWidget);
    expect(fakeBudgetRepo.inserted, isEmpty);

    ScaffoldMessenger.of(
      tester.element(find.byType(AddBudgetScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '0');
    await tester.tap(find.text('Save Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a valid amount'), findsOneWidget);
    expect(fakeBudgetRepo.inserted, isEmpty);
  });

  testWidgets('AddBudgetScreen saves Money minor units via IBudgetRepository', (
    tester,
  ) async {
    final fakeBudgetRepo = _FakeBudgetRepository();
    final router = GoRouter(
      initialLocation: '/add-budget',
      routes: [
        GoRoute(
          path: '/add-budget',
          builder: (_, __) => const AddBudgetScreen(),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, __) => const Scaffold(body: Text('Settings Home')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentSessionProvider.overrideWithValue(null),
          supabaseClientProvider
              .overrideWithValue(_FakeSupabaseClient(testUser)),
          categoryRepositoryProvider
              .overrideWithValue(_FakeCategoryRepository()),
          budgetRepositoryProvider.overrideWithValue(fakeBudgetRepo),
        ],
        child: MaterialApp.router(
          theme: AppTheme.buildTheme(brightness: Brightness.dark),
          routerConfig: router,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, '2,500.50');
    await tester.tap(find.text('Save Budget'));
    await tester.pumpAndSettle();

    expect(fakeBudgetRepo.inserted, hasLength(1));
    final saved = fakeBudgetRepo.inserted.first;
    expect(saved.userId, 'test-user-1');
    expect(saved.amount, const Money.fromMinorUnits(250050));
    expect(saved.categoryId, isNull);
  });
}
