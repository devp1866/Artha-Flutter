import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../core/services/share_inbox_service.dart';
import '../../core/supabase/supabase_provider.dart';
import '../../core/theme/app_motion.dart';
import '../../features/accounts/screens/accounts_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/sign_up_screen.dart';
import '../../features/auth/screens/email_confirm_screen.dart';
import '../../features/demo/demo_mode_service.dart';
import '../../features/incomes/screens/incomes_screen.dart';
import '../../features/share/screens/share_review_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/expenses/screens/add_expense_screen.dart';
import '../../features/history/screens/history_screen.dart';
import '../../features/history/screens/catch_up_screen.dart';
import '../../features/categories/screens/categories_screen.dart';
import '../../features/subscriptions/screens/subscriptions_screen.dart';
import '../../features/subscriptions/screens/add_subscription_screen.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/insights/screens/insights_screen.dart';
import '../../features/analytics/screens/year_in_review_screen.dart';
import '../../features/analytics/screens/budgets_screen.dart';
import '../../features/analytics/screens/edit_budget_screen.dart';
import '../../features/analytics/models/budget.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/settings/screens/add_budget_screen.dart';
import '../../features/settings/screens/add_recurring_expense_screen.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/settings/screens/recurring_expenses_screen.dart';
import '../../features/settings/screens/manage_imports_screen.dart';
import '../../features/settings/screens/notification_settings_screen.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/auth/screens/update_password_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/onboarding/screens/setup_wizard_screen.dart';
import '../../features/auth/screens/totp_verify_screen.dart';
import '../../core/theme/theme_provider.dart';
import '../../features/ledger/screens/ledger_shell.dart';
import '../../features/ledger/screens/add_entry_screen.dart';
import '../../features/ledger/screens/person_detail_screen.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/ledger/models/ledger_entry.dart';

// Route name constants — use these instead of raw strings
abstract final class AppRoutes {
  static const String login = '/login';
  static const String signUp = '/sign-up';
  static const String emailConfirm = '/confirm-email';
  static const String totpVerify = '/totp-verify';
  static const String onboarding = '/onboarding';
  static const String setupWizard = '/setup-wizard';
  static const String shell = '/';
  static const String home = '/home';
  static const String addExpense = '/add';
  static const String catchUp = '/catch-up';
  static const String analytics = '/analytics';
  static const String history = '/history';
  static const String settings = '/settings';
  static const String subscriptions = '/subscriptions';
  static const String addSubscription = '/add-subscription';
  static const String yearInReview = '/year-in-review';
  static const String manageImports = '/settings/manage-imports';
  static const String addBudget = '/settings/add-budget';
  static const String budgets = '/settings/budgets';
  static const String editBudget = '/settings/edit-budget';
  static const String recurringExpenses = '/settings/recurring-expenses';
  static const String addRecurringExpense = '/settings/add-recurring-expense';
  static const String categories = '/settings/categories';
  static const String updatePassword = '/update-password';
  // Ledger sub-app routes
  static const String ledger = '/ledger';
  static const String ledgerAddEntry = '/ledger/add-entry';
  static const String ledgerPersonDetail = '/ledger/person';
  static const String notificationSettings = '/settings/notifications';
  static const String accounts = '/settings/accounts';
  static const String incomes = '/incomes';
  static const String shareReview = '/share-review';
}

// Global navigator key for deep linking from notifications
final rootNavigatorKey = GlobalKey<NavigatorState>();
final pendingDeepLinkProvider = StateProvider<String?>((ref) => null);

final appRouterProvider = Provider<GoRouter>((ref) {
  // Rebuild router when auth state changes
  final notifier = _AuthRouterNotifier(ref);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    refreshListenable: notifier,
    initialLocation: AppRoutes.login,
    debugLogDiagnostics: kDebugMode,
    errorBuilder: (context, state) => const HomeScreen(),
    redirect: (BuildContext context, GoRouterState state) {
      final uri = state.uri;

      // Handle artha:// custom scheme or direct aliases
      if (uri.scheme == 'artha') {
        if (uri.host == 'add-expense' || uri.path.contains('add-expense')) {
          return AppRoutes.addExpense;
        }
        if (uri.host == 'insights' || uri.path.contains('insights')) {
          return AppRoutes.analytics;
        }
        if (uri.host == 'ledger' && uri.path.contains('add-entry')) {
          return AppRoutes.ledgerAddEntry;
        }
        if (uri.host == 'ledger' || uri.path.contains('ledger')) {
          return AppRoutes.ledger;
        }
        return AppRoutes.home;
      }

      final isDemo = ref.read(demoModeActiveProvider);
      if (isDemo) {
        if (state.matchedLocation == AppRoutes.login ||
            state.matchedLocation == AppRoutes.signUp) {
          return AppRoutes.home;
        }
        return null;
      }

      final session = ref.read(supabaseClientProvider).auth.currentSession;
      final isConfirmed =
          session != null && session.user.emailConfirmedAt != null;
      
      final authState = ref.read(authProvider);

      final onAuthScreen = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.signUp ||
          state.matchedLocation == AppRoutes.emailConfirm ||
          state.matchedLocation == AppRoutes.totpVerify;

      // Allow unconditional access to update-password
      if (state.matchedLocation == AppRoutes.updatePassword) return null;

      // Not authenticated → push to login (unless already on auth screen)
      if (!isConfirmed && !onAuthScreen) return AppRoutes.login;

      // MFA Check — enforces aal2 both after signIn() and on cold-start recovery.
      if (isConfirmed) {
        final mfaLevel = ref
            .read(supabaseClientProvider)
            .auth
            .mfa
            .getAuthenticatorAssuranceLevel();
        final needsMfa = authState.status == AuthStatus.mfaRequired ||
            (mfaLevel.nextLevel == sb.AuthenticatorAssuranceLevels.aal2 &&
                mfaLevel.currentLevel != sb.AuthenticatorAssuranceLevels.aal2);
        if (needsMfa) {
          if (state.matchedLocation != AppRoutes.totpVerify) {
            return AppRoutes.totpVerify;
          }
          return null;
        }
      }

      // Authenticated logic
      if (isConfirmed && authState.status != AuthStatus.mfaRequired) {
        final prefs = ref.read(sharedPreferencesProvider);
        final hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;

        if (!hasSeenOnboarding && 
            state.matchedLocation != AppRoutes.onboarding &&
            state.matchedLocation != AppRoutes.setupWizard) {
          return AppRoutes.onboarding;
        }

        // Check for pending deep link
        final pendingLink = ref.read(pendingDeepLinkProvider);
        if (pendingLink != null && hasSeenOnboarding) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.read(pendingDeepLinkProvider.notifier).state = null;
          });
          if (state.matchedLocation != pendingLink) {
            return pendingLink;
          }
        }

        // Authenticated and finished onboarding → don't let them stay on auth screens
        if (hasSeenOnboarding && onAuthScreen && pendingLink == null) {
          return AppRoutes.home;
        }
      }

      return null; // no redirect
    },
    routes: [
      // Root route fallback
      GoRoute(
        path: '/',
        name: 'root',
        redirect: (context, state) => AppRoutes.home,
      ),
      GoRoute(
        path: '/add-expense',
        redirect: (context, state) => AppRoutes.addExpense,
      ),
      GoRoute(
        path: '/insights',
        redirect: (context, state) => AppRoutes.analytics,
      ),
      // Auth routes
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        pageBuilder: (context, state) =>
            AppPageTransitions.crossFade(state, const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        name: 'signUp',
        pageBuilder: (context, state) =>
            AppPageTransitions.crossFade(state, const SignUpScreen()),
      ),
      GoRoute(
        path: AppRoutes.emailConfirm,
        name: 'emailConfirm',
        pageBuilder: (context, state) {
          final email = state.uri.queryParameters['email'] ?? '';
          return AppPageTransitions.crossFade(
            state,
            EmailConfirmScreen(email: email),
          );
        },
      ),

      // Add Expense — full-screen modal (outside shell so no bottom nav)
      GoRoute(
        path: AppRoutes.addExpense,
        name: 'addExpense',
        pageBuilder: (context, state) {
          final existing = state.extra as Expense?;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            AddExpenseScreen(existing: existing),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.catchUp,
        name: 'catchUp',
        pageBuilder: (context, state) =>
            AppPageTransitions.modalSheetSlideUp(state, const CatchUpScreen()),
      ),
      GoRoute(
        path: AppRoutes.updatePassword,
        name: 'updatePassword',
        pageBuilder: (context, state) =>
            AppPageTransitions.crossFade(state, const UpdatePasswordScreen()),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'onboarding',
        pageBuilder: (context, state) =>
            AppPageTransitions.crossFade(state, const OnboardingScreen()),
      ),
      GoRoute(
        path: AppRoutes.setupWizard,
        name: 'setupWizard',
        pageBuilder: (context, state) =>
            AppPageTransitions.sharedAxisPush(state, const SetupWizardScreen()),
      ),
      GoRoute(
        path: AppRoutes.totpVerify,
        name: 'totpVerify',
        pageBuilder: (context, state) =>
            AppPageTransitions.crossFade(state, const TotpVerifyScreen()),
      ),

      // ── Personal Ledger sub-app ─────────────────────────────────────
      GoRoute(
        path: AppRoutes.ledger,
        name: 'ledger',
        pageBuilder: (context, state) => AppPageTransitions.sharedAxisPush(
          state,
          const LedgerShell(child: SizedBox.shrink()),
        ),
      ),
      GoRoute(
        path: AppRoutes.ledgerAddEntry,
        name: 'ledgerAddEntry',
        pageBuilder: (context, state) {
          final personId = state.uri.queryParameters['personId'];
          final entry = state.extra as LedgerEntry?;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            AddEntryScreen(
              preselectedPersonId: personId,
              existingEntry: entry,
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.ledgerPersonDetail,
        name: 'ledgerPersonDetail',
        pageBuilder: (context, state) {
          final person = state.extra as LedgerPerson;
          return AppPageTransitions.sharedAxisPush(
            state,
            PersonDetailScreen(
              personId: person.id,
              personName: person.name,
              personEmoji: person.avatarEmoji,
            ),
          );
        },
      ),

      // Settings modals
      GoRoute(
        path: AppRoutes.manageImports,
        name: 'manageImports',
        pageBuilder: (context, state) => AppPageTransitions.sharedAxisPush(
          state,
          const ManageImportsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.addBudget,
        name: 'addBudget',
        pageBuilder: (context, state) => AppPageTransitions.modalSheetSlideUp(
          state,
          const AddBudgetScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.budgets,
        name: 'budgets',
        pageBuilder: (context, state) =>
            AppPageTransitions.sharedAxisPush(state, const BudgetsScreen()),
      ),
      GoRoute(
        path: AppRoutes.editBudget,
        name: 'editBudget',
        pageBuilder: (context, state) {
          final budget = state.extra as Budget;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            EditBudgetScreen(budget: budget),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.recurringExpenses,
        name: 'recurringExpenses',
        pageBuilder: (context, state) => AppPageTransitions.sharedAxisPush(
          state,
          const RecurringExpensesScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.addRecurringExpense,
        name: 'addRecurringExpense',
        pageBuilder: (context, state) {
          final existing = state.extra as RecurringExpense?;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            AddRecurringExpenseScreen(existing: existing),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.notificationSettings,
        name: 'notificationSettings',
        pageBuilder: (context, state) => AppPageTransitions.sharedAxisPush(
          state,
          const NotificationSettingsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.accounts,
        name: 'accounts',
        pageBuilder: (context, state) =>
            AppPageTransitions.sharedAxisPush(state, const AccountsScreen()),
      ),
      GoRoute(
        path: AppRoutes.incomes,
        name: 'incomes',
        pageBuilder: (context, state) =>
            AppPageTransitions.sharedAxisPush(state, const IncomesScreen()),
      ),
      GoRoute(
        path: AppRoutes.shareReview,
        name: 'shareReview',
        pageBuilder: (context, state) {
          final item = state.extra as SharedInboxItem;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            ShareReviewScreen(item: item),
          );
        },
      ),

      GoRoute(
        path: AppRoutes.categories,
        name: 'categories',
        pageBuilder: (context, state) =>
            AppPageTransitions.sharedAxisPush(state, const CategoriesScreen()),
      ),
      
      // Main shell (bottom nav)
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.analytics,
            name: 'analytics',
            builder: (context, state) => const InsightsScreen(),
          ),
          GoRoute(
            path: AppRoutes.history,
            name: 'history',
            builder: (context, state) => const HistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.subscriptions,
        name: 'subscriptions',
        pageBuilder: (context, state) => AppPageTransitions.sharedAxisPush(
          state,
          const SubscriptionsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.addSubscription,
        pageBuilder: (context, state) {
          final sub = state.extra as Subscription?;
          return AppPageTransitions.modalSheetSlideUp(
            state,
            AddSubscriptionScreen(existing: sub),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.yearInReview,
        pageBuilder: (context, state) {
          final yearStr = state.uri.queryParameters['year'];
          final parsed = yearStr != null ? int.tryParse(yearStr) : null;
          final year = (parsed != null && parsed >= 2000 && parsed <= 2100)
              ? parsed
              : DateTime.now().year;
          return AppPageTransitions.crossFade(
            state,
            YearInReviewScreen(year: year),
          );
        },
      ),
    ],
  );
});

// ChangeNotifier that fires when Supabase auth state changes,
// triggering GoRouter to re-evaluate redirects.
class _AuthRouterNotifier extends ChangeNotifier {
  _AuthRouterNotifier(Ref ref) {
    ref.listen<AsyncValue<sb.AuthState>>(authStateProvider, (_, __) {
      notifyListeners();
    });
    ref.listen<String?>(pendingDeepLinkProvider, (_, __) {
      notifyListeners();
    });
    ref.listen<bool>(demoModeActiveProvider, (_, __) {
      notifyListeners();
    });
  }
}
