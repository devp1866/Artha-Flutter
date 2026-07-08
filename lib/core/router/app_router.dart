import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../core/supabase/supabase_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/sign_up_screen.dart';
import '../../features/auth/screens/email_confirm_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/expenses/screens/add_expense_screen.dart';
import '../../features/history/screens/history_screen.dart';
import '../../features/analytics/screens/analytics_screen.dart';

// Route name constants — use these instead of raw strings
abstract final class AppRoutes {
  static const String login = '/login';
  static const String signUp = '/sign-up';
  static const String emailConfirm = '/confirm-email';
  static const String shell = '/';
  static const String home = '/home';
  static const String addExpense = '/add';
  static const String analytics = '/analytics';
  static const String history = '/history';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  // Rebuild router when auth state changes
  final notifier = _AuthRouterNotifier(ref);

  return GoRouter(
    refreshListenable: notifier,
    initialLocation: AppRoutes.login,
    debugLogDiagnostics: true,
    redirect: (BuildContext context, GoRouterState state) {
      final session = ref.read(supabaseClientProvider).auth.currentSession;
      final isConfirmed =
          session != null && session.user.emailConfirmedAt != null;

      final onAuthScreen = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.signUp ||
          state.matchedLocation == AppRoutes.emailConfirm;

      // Not authenticated → push to login (unless already on auth screen)
      if (!isConfirmed && !onAuthScreen) return AppRoutes.login;

      // Authenticated → don't let them stay on auth screens
      if (isConfirmed && onAuthScreen) return AppRoutes.home;

      return null; // no redirect
    },
    routes: [
      // Auth routes
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        name: 'signUp',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.emailConfirm,
        name: 'emailConfirm',
        builder: (context, state) {
          final email = state.uri.queryParameters['email'] ?? '';
          return EmailConfirmScreen(email: email);
        },
      ),

      // Add Expense — full-screen modal (outside shell so no bottom nav)
      GoRoute(
        path: AppRoutes.addExpense,
        name: 'addExpense',
        builder: (context, state) => const AddExpenseScreen(),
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
            builder: (context, state) => const AnalyticsScreen(),
          ),
          GoRoute(
            path: AppRoutes.history,
            name: 'history',
            builder: (context, state) => const HistoryScreen(),
          ),
        ],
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
  }
}
