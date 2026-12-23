import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../accounts/providers/account_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';

/// Streamlined 3-step Quick Add sheet:
///   1. Amount
///   2. Suggested category (from merchant history)
///   3. Save (note/account stay optional)
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key});

  static Future<bool?> show(BuildContext context) => showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.appColors.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => const QuickAddSheet(),
      );

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _amountCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  late String _selectedCategoryId;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = ref.read(categoryProvider).first.id;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    super.dispose();
  }

  void _suggestCategoryFromHistory(String text) {
    final query = text.trim().toLowerCase();
    if (query.length < 3) return;
    final history = ref.read(allExpensesProvider).valueOrNull ?? const [];
    final counts = <String, int>{};
    for (final e in history) {
      final note = (e.note ?? '').toLowerCase();
      if (note.contains(query)) {
        counts[e.categoryId] = (counts[e.categoryId] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return;
    final best =
        counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    if (best != _selectedCategoryId) {
      setState(() => _selectedCategoryId = best);
    }
  }

  Future<void> _save() async {
    final amount = Money.tryParse(_amountCtrl.text);
    if (amount == null || !amount.isPositive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount greater than 0.')),
      );
      return;
    }
    final userId = ref.read(currentSessionProvider)?.user.id;
    if (userId == null) return;

    setState(() => _isSaving = true);
    try {
      AppHaptics.mediumImpact();
      await ref.read(expenseRepositoryProvider).insert(
            Expense(
              id: '',
              userId: userId,
              categoryId: _selectedCategoryId,
              amount: amount,
              date: DateTime.now(),
              note: _merchantCtrl.text.trim().isEmpty
                  ? null
                  : _merchantCtrl.text.trim(),
              accountId: ref.read(lastUsedAccountIdProvider),
              createdAt: DateTime.now(),
            ),
          );
      ref.read(expenseDataVersionProvider.notifier).state++;
      ref.invalidate(monthlyExpensesProvider);
      ref.invalidate(allExpensesProvider);
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoryProvider);
    final currencyCode = ref.watch(currencyProvider);
    final colors = context.appColors;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Quick Add',
            style: AppTextStyles.titleMd(color: colors.onSurface),
          ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            label: 'Expense amount in $currencyCode',
            child: TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.headlineLg(color: colors.onSurface),
              decoration: InputDecoration(
                labelText: '1. Amount',
                prefixText: '$currencyCode ',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _merchantCtrl,
            decoration: const InputDecoration(
              labelText: 'Merchant or note (optional)',
              hintText: 'Auto-suggests category from history',
            ),
            onChanged: _suggestCategoryFromHistory,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '2. Category',
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: categories.take(8).map((c) {
              final selected = c.id == _selectedCategoryId;
              return ChoiceChip(
                label: Text(c.name),
                selected: selected,
                onSelected: (_) => setState(() => _selectedCategoryId = c.id),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            button: true,
            label: 'Save quick expense',
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('3. Save'),
            ),
          ),
        ],
      ),
    );
  }
}
