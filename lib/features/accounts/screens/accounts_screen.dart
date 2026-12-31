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
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../demo/demo_mode_service.dart';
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
      body: SmoothStateSwitcher(
        alignment: Alignment.topCenter,
        child: accountsAsync.when(
          loading: () => const ListShimmer(
            key: ValueKey('accounts_loading'),
            count: 4,
            itemHeight: 68,
          ),
          error: (_, __) => AppErrorView(
            key: const ValueKey('accounts_error'),
            message: 'Unable to load accounts.',
            onRetry: () => ref.invalidate(accountsProvider),
          ),
          data: (accounts) {
            final active = accounts.where((a) => !a.isArchived).toList();
            final archived = accounts.where((a) => a.isArchived).toList();
            final unassignedSpend = spendByAccount[null] ?? Money.zero;

            return RefreshIndicator(
              key: const ValueKey('accounts_data'),
            onRefresh: () => ref.refresh(accountsProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                96,
              ),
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
    final result = await showDialog<({String name, AccountType type})>(
      context: context,
      builder: (_) => _AccountDialog(existing: existing),
    );

    if (result == null || !context.mounted) return;
    final isDemo = ref.read(demoModeActiveProvider);
    final userId = isDemo
        ? demoUserId
        : ref.read(currentSessionProvider)?.user.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in again to save this account.'),
        ),
      );
      return;
    }

    AppHaptics.lightImpact();
    final repo = ref.read(accountRepositoryProvider);
    try {
      if (existing != null) {
        await repo.update(
          existing.copyWith(
            name: result.name,
            type: result.type,
          ),
        );
      } else {
        await repo.insert(
          Account(
            id: '',
            userId: userId,
            name: result.name,
            type: result.type,
            createdAt: DateTime.now(),
          ),
        );
      }
      ref.invalidate(accountsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save account: $e')),
        );
      }
    }
  }
}

class _AccountDialog extends StatefulWidget {
  final Account? existing;

  const _AccountDialog({this.existing});

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  late final TextEditingController _nameCtrl;
  late AccountType _selectedType;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _selectedType = widget.existing?.type ?? AccountType.upi;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Account' : 'Edit Account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                if (_nameError != null) {
                  setState(() => _nameError = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Account Name',
                hintText: 'e.g. HDFC Savings, PhonePe UPI',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<AccountType>(
              initialValue: _selectedType,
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
                if (v != null) setState(() => _selectedType = v);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) {
              setState(() => _nameError = 'Please enter an account name');
              return;
            }
            Navigator.pop(context, (name: name, type: _selectedType));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
