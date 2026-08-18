import 'package:go_router/go_router.dart';
import 'package:quick_actions/quick_actions.dart';
import '../router/app_router.dart';

// =============================================================================
// App Shortcuts Service
// Registers Android long-press icon shortcuts:
//   1. "Add Expense"      → /add
//   2. "Add Ledger Entry" → /ledger/add-entry
// =============================================================================

class ShortcutsService {
  static const _quickActions = QuickActions();

  static void init(GoRouter router) {
    // 1. Handle shortcut taps (including cold-start deep links)
    _quickActions.initialize((shortcutType) {
      switch (shortcutType) {
        case 'add_expense':
          Future.microtask(() => router.go(AppRoutes.addExpense));
          break;
        case 'add_ledger_entry':
          Future.microtask(() => router.go(AppRoutes.ledgerAddEntry));
          break;
      }
    });

    // 2. Register shortcuts on the OS
    _quickActions.setShortcutItems([
      const ShortcutItem(
        type: 'add_expense',
        localizedTitle: 'Add Expense',
        icon: 'ic_shortcut_add_expense', // drawable resource name (fallback: default icon)
      ),
      const ShortcutItem(
        type: 'add_ledger_entry',
        localizedTitle: 'Add Ledger Entry',
        icon: 'ic_shortcut_ledger', // drawable resource name
      ),
    ]);
  }
}
