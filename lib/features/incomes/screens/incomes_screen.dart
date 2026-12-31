import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
import '../../accounts/providers/account_provider.dart';
import '../../accounts/widgets/account_picker_field.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/income.dart';
import '../providers/income_provider.dart';
import '../repositories/income_repository.dart';

/// Offline-first income management screen with one-tap "Repeat last salary".
class IncomesScreen extends ConsumerWidget {
  const IncomesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final incomesAsync = ref.watch(allIncomesProvider);
    final lastSalary = ref.watch(lastSalaryIncomeProvider);
    final accounts = ref.watch(activeAccountsProvider);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Income & Cash Flow'),
        actions: [
          IconButton(
            tooltip: 'Add Income',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showIncomeSheet(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          if (lastSalary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                0,
              ),
              child: Card(
                color: colors.secondaryContainer.withValues(alpha: 0.14),
                child: ListTile(
                  leading: Icon(
                    Icons.repeat_rounded,
                    color: colors.secondary,
                  ),
                  title: const Text('Repeat last salary'),
                  subtitle: Text(
                    '${lastSalary.source} • ${formatCurrency(lastSalary.amount, currencyCode, isMasked: isMasked)}',
                  ),
                  trailing: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () => _repeatSalary(context, ref, lastSalary),
                    child: const Text('Add Today'),
                  ),
                ),
              ),
            ),
          Expanded(
            child: SmoothStateSwitcher(
              alignment: Alignment.topCenter,
              child: incomesAsync.when(
                loading: () => const ListShimmer(
                  key: ValueKey('incomes_loading'),
                  count: 5,
                  itemHeight: 68,
                ),
                error: (_, __) => AppErrorView(
                  key: const ValueKey('incomes_error'),
                  message: 'Unable to load income history.',
                  onRetry: () => ref.invalidate(allIncomesProvider),
                ),
                data: (incomes) {
                  if (incomes.isEmpty) {
                    return Center(
                      key: const ValueKey('incomes_empty'),
                      child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 48,
                            color: colors.outline,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'No income recorded yet',
                            style: AppTextStyles.titleMd(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Add salary or freelance credits to track cash flow and Safe to Spend. Repayments from friends stay in Ledger.',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final accountNames = {
                  for (final a in accounts) a.id: a.name,
                };

                return ListView.separated(
                  key: const ValueKey('incomes_data'),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    96,
                  ),
                  itemCount: incomes.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.xs),
                  itemBuilder: (ctx, i) {
                    final item = incomes[i];
                    final accName = item.accountId != null
                        ? accountNames[item.accountId]
                        : null;
                    return Dismissible(
                      key: ValueKey(item.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: colors.error,
                        child: Icon(Icons.delete_outline, color: colors.onError),
                      ),
                      onDismissed: (_) async {
                        await ref
                            .read(incomeRepositoryProvider)
                            .delete(item.id, userId: item.userId);
                        ref.read(incomeDataVersionProvider.notifier).state++;
                      },
                      child: Card(
                        color: colors.surfaceContainerHigh,
                        child: ListTile(
                          onTap: () =>
                              _showIncomeSheet(context, ref, existing: item),
                          leading: CircleAvatar(
                            backgroundColor:
                                colors.secondaryContainer.withValues(alpha: 0.2),
                            child: Icon(
                              Icons.south_west_rounded,
                              color: colors.secondary,
                            ),
                          ),
                          title: Text(item.source),
                          subtitle: Text(
                            [
                              DateFormat('dd MMM yyyy').format(item.date),
                              if (accName != null) accName,
                              if (item.note != null && item.note!.isNotEmpty)
                                item.note!,
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            '+${formatCurrency(item.amount, currencyCode, isMasked: isMasked)}',
                            style: AppTextStyles.dataMono(
                              color: colors.secondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showIncomeSheet(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Income'),
      ),
    );
  }

  Future<void> _repeatSalary(
    BuildContext context,
    WidgetRef ref,
    Income template,
  ) async {
    AppHaptics.mediumImpact();
    final now = DateTime.now();
    await ref.read(incomeRepositoryProvider).insert(
          Income(
            id: '',
            userId: template.userId,
            amount: template.amount,
            source: template.source,
            accountId: template.accountId,
            date: now,
            note: 'Repeated from ${DateFormat('MMM yyyy').format(template.date)}',
            createdAt: now,
          ),
        );
    ref.read(incomeDataVersionProvider.notifier).state++;
    ref.invalidate(monthlyExpensesProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${template.source} for today.')),
      );
    }
  }

  Future<void> _showIncomeSheet(
    BuildContext context,
    WidgetRef ref, {
    Income? existing,
  }) async {
    final amountCtrl = TextEditingController(
      text: existing?.amount.toDecimalString() ?? '',
    );
    final sourceCtrl = TextEditingController(text: existing?.source ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    DateTime selectedDate = existing?.date ?? DateTime.now();
    final accounts = ref.read(activeAccountsProvider);
    String? selectedAccountId =
        existing?.accountId ?? ref.read(lastUsedAccountIdProvider);

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerLow,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                existing == null ? 'Add Income' : 'Edit Income',
                style: AppTextStyles.titleMd(color: ctx.appColors.onSurface),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: amountCtrl,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: sourceCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Source',
                  hintText: 'e.g. Salary, Freelance, Dividend',
                ),
              ),
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                AccountPickerField(
                  accounts: accounts,
                  selectedAccountId: selectedAccountId,
                  label: 'Account (optional)',
                  emptyLabel: 'Unassigned',
                  onChanged: (v) => setSheetState(() => selectedAccountId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (Optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(DateFormat('dd MMM yyyy').format(selectedDate)),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) {
                    setSheetState(() => selectedDate = picked);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () {
                  final amt = Money.tryParse(amountCtrl.text);
                  if (amt == null ||
                      !amt.isPositive ||
                      sourceCtrl.text.trim().isEmpty) {
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Save Income'),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved != true) return;
    final userId = ref.read(currentSessionProvider)?.user.id;
    if (userId == null) return;
    final amt = Money.tryParse(amountCtrl.text);
    if (amt == null || !amt.isPositive) return;

    await ref.read(lastUsedAccountIdProvider.notifier).setLastUsed(
          selectedAccountId,
        );

    final repo = ref.read(incomeRepositoryProvider);
    final note = noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim();
    if (existing != null) {
      await repo.update(
        existing.copyWith(
          amount: amt,
          source: sourceCtrl.text.trim(),
          accountId: selectedAccountId,
          clearAccountId: selectedAccountId == null,
          date: selectedDate,
          note: note,
        ),
      );
    } else {
      await repo.insert(
        Income(
          id: '',
          userId: userId,
          amount: amt,
          source: sourceCtrl.text.trim(),
          accountId: selectedAccountId,
          date: selectedDate,
          note: note,
          createdAt: DateTime.now(),
        ),
      );
    }
    ref.read(incomeDataVersionProvider.notifier).state++;
  }
}
