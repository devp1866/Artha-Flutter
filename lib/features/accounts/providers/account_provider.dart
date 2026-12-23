import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/money.dart';
import '../../demo/demo_mode_service.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/account.dart';
import '../repositories/account_repository.dart';

const _lastUsedAccountPrefKey = 'last_used_account_id_v1';

final accountsProvider = FutureProvider.autoDispose<List<Account>>((ref) async {
  final isDemo = ref.watch(demoModeActiveProvider);
  final userId = isDemo
      ? demoUserId
      : ref.watch(currentSessionProvider)?.user.id;
  if (userId == null) return const [];
  final repo = ref.watch(accountRepositoryProvider);
  return repo.ensureDefaultAccounts(userId);
});

final activeAccountsProvider = Provider.autoDispose<List<Account>>((ref) {
  final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
  return accounts.where((a) => !a.isArchived).toList();
});

/// Remembers the last account chosen by the user for fast expense/income entry.
final lastUsedAccountIdProvider =
    StateNotifierProvider<LastUsedAccountNotifier, String?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LastUsedAccountNotifier(prefs.getString(_lastUsedAccountPrefKey), ref);
});

class LastUsedAccountNotifier extends StateNotifier<String?> {
  final Ref _ref;

  LastUsedAccountNotifier(super.initial, this._ref);

  Future<void> setLastUsed(String? accountId) async {
    state = accountId;
    final prefs = _ref.read(sharedPreferencesProvider);
    if (accountId == null || accountId.isEmpty) {
      await prefs.remove(_lastUsedAccountPrefKey);
    } else {
      await prefs.setString(_lastUsedAccountPrefKey, accountId);
    }
  }
}

/// Computes current-month spending grouped by `accountId` (unassigned rows
/// map to `null`).
final monthlySpendByAccountProvider =
    Provider.autoDispose<Map<String?, Money>>((ref) {
  final expenses = ref.watch(monthlyExpensesProvider).valueOrNull ?? const [];
  final totals = <String?, Money>{};
  for (final e in expenses) {
    totals[e.accountId] = (totals[e.accountId] ?? Money.zero) + e.amount;
  }
  return totals;
});
