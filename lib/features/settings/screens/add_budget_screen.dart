import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/widget_sync_helper.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/utils/money.dart';
import '../../analytics/models/budget.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../analytics/providers/budget_provider.dart';

class AddBudgetScreen extends ConsumerStatefulWidget {
  const AddBudgetScreen({super.key});

  @override
  ConsumerState<AddBudgetScreen> createState() => _AddBudgetScreenState();
}

class _AddBudgetScreenState extends ConsumerState<AddBudgetScreen> {
  final _amountCtrl = TextEditingController();
  String? _selectedCategoryId; // null = overall
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  bool _isSaving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    AppHaptics.mediumImpact();
    final amountText = _amountCtrl.text.trim().replaceAll(',', '');
    if (amountText.isEmpty) {
      _showSnack('Please enter an amount', isError: true);
      return;
    }
    final amount = Money.tryParse(amountText);
    if (amount == null || !amount.isPositive) {
      _showSnack('Please enter a valid amount', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
      if (userId == null) throw Exception('Not logged in');

      await ref.read(budgetRepositoryProvider).insertBudget(
            Budget(
              id: '',
              userId: userId,
              year: _selectedYear,
              month: _selectedMonth,
              categoryId: _selectedCategoryId,
              amount: amount,
            ),
          );

      ref.invalidate(monthlyBudgetsProvider);
      ref.invalidate(homeBudgetsProvider);
      unawaited(refreshWidgetsFromRepo(ref));
      
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.settings);
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
      setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? context.appColors.error : context.appColors.primaryContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Budget'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.settings);
            }
          },
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Amount
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.headlineLg(color: context.appColors.onSurface),
              decoration: InputDecoration(
                labelText: 'Budget Amount',
                prefixText: '${ref.watch(currencyProvider)} ',
                prefixStyle: AppTextStyles.headlineLg(color: context.appColors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Period
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selectedMonth,
                    decoration: const InputDecoration(labelText: 'Month'),
                    items: List.generate(12, (i) => i + 1).map((m) {
                      final monthName = DateFormat('MMMM').format(DateTime(2000, m));
                      return DropdownMenuItem(value: m, child: Text(monthName));
                    }).toList(),
                    onChanged: (v) {
                      AppHaptics.selectionClick();
                      setState(() => _selectedMonth = v!);
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selectedYear,
                    decoration: const InputDecoration(labelText: 'Year'),
                    items: [DateTime.now().year, DateTime.now().year + 1].map((y) {
                      return DropdownMenuItem(value: y, child: Text('$y'));
                    }).toList(),
                    onChanged: (v) {
                      AppHaptics.selectionClick();
                      setState(() => _selectedYear = v!);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // Category
            DropdownButtonFormField<String?>(
              initialValue: _selectedCategoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Overall (All Categories)')),
                ...ref.watch(categoryProvider).map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
              ],
              onChanged: (v) {
                AppHaptics.selectionClick();
                setState(() => _selectedCategoryId = v);
              },
            ),
            const SizedBox(height: 32),

            // Save
            ElevatedButton(
              onPressed: _isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: context.appColors.primaryContainer,
                foregroundColor: context.appColors.onPrimaryContainer,
              ),
              child: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save Budget'),
            ),
          ],
        ),
      ),
    );
  }
}
