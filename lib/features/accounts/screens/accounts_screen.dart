import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../models/account.dart';
import '../providers/account_provider.dart';
import '../repositories/account_repository.dart';

/// Manage payment methods / accounts (archive instead of delete).
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final accountsAsync = ref.watch(accountsProvider);
    final spendByAccount = ref.watch(monthlySpendByAccountProvider);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          IconButton(
            tooltip: 'Add Account',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showAccountDialog(context, ref),
          ),
        ],
      ),
      body: accountsAsync.when(
        loading: () => const ListShimmer(count: 4, itemHeight: 68),
        error: (_, __) => AppErrorView(
          message: 'Unable to load accounts.',
          onRetry: () => ref.invalidate(accountsProvider),
        ),
        data: (accounts) {
          final active = accounts.where((a) => !a.isArchived).toList();
          final archived = accounts.where((a) => a.isArchived).toList();
          final unassignedSpend = spendByAccount[null] ?? Money.zero;

          return RefreshIndicator(
            onRefresh: () => ref.refresh(accountsProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
              Text(
                'ACTIVE PAYMENT METHODS',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final acc in active)
                Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  color: colors.surfaceContainerHigh,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          colors.primaryContainer.withValues(alpha: 0.2),
                      child: Icon(acc.type.icon, color: colors.primary),
                    ),
                    title: Text(acc.name),
                    subtitle: Text(
                      '${acc.type.label} • This month: ${formatCurrency(spendByAccount[acc.id] ?? Money.zero, currencyCode, isMasked: isMasked)}',
                    ),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Account actions',
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await _showAccountDialog(context, ref, existing: acc);
                        } else if (value == 'archive') {
                          await ref.read(accountRepositoryProvider).setArchived(
                                acc.id,
                                userId: acc.userId,
                                isArchived: true,
                              );
                          ref.invalidate(accountsProvider);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Rename / Edit')),
                        PopupMenuItem(value: 'archive', child: Text('Archive')),
                      ],
                    ),
                  ),
                ),
              if (unassignedSpend.isPositive)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    'Unassigned expenses this month: ${formatCurrency(unassignedSpend, currencyCode, isMasked: isMasked)}',
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                  ),
                ),
              if (archived.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'ARCHIVED',
                  style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final acc in archived)
                  Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    color: colors.surfaceContainerLow,
                    child: ListTile(
                      leading: Icon(
                        acc.type.icon,
                        color: colors.outline,
                      ),
                      title: Text(
                        acc.name,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      subtitle: Text(
                        '${acc.type.label} • Archived',
                        style: TextStyle(color: colors.outline),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          await ref.read(accountRepositoryProvider).setArchived(
                                acc.id,
                                userId: acc.userId,
                                isArchived: false,
                              );
                          ref.invalidate(accountsProvider);
                        },
                        child: const Text('Restore'),
                      ),
                    ),
                  ),
              ],
            ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAccountDialog(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Account'),
      ),
    );
  }

  Future<void> _showAccountDialog(
    BuildContext context,
    WidgetRef ref, {
    Account? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedType = existing?.type ?? AccountType.upi;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Account' : 'Edit Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Account Name',
                  hintText: 'e.g. HDFC Savings, PhonePe UPI',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<AccountType>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Type'),
                items: AccountType.values
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(t.label),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => selectedType = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    final userId = ref.read(currentSessionProvider)?.user.id;
    if (userId == null) return;

    AppHaptics.lightImpact();
    final repo = ref.read(accountRepositoryProvider);
    if (existing != null) {
      await repo.update(
        existing.copyWith(
          name: nameCtrl.text.trim(),
          type: selectedType,
        ),
      );
    } else {
      await repo.insert(
        Account(
          id: '',
          userId: userId,
          name: nameCtrl.text.trim(),
          type: selectedType,
          createdAt: DateTime.now(),
        ),
      );
    }
    ref.invalidate(accountsProvider);
  }
}
