import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/providers/currency_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../models/budget.dart';
import '../providers/budget_provider.dart';

class EditBudgetScreen extends ConsumerStatefulWidget {
  final Budget budget;
  const EditBudgetScreen({super.key, required this.budget});

  @override
  ConsumerState<EditBudgetScreen> createState() => _EditBudgetScreenState();
}

class _EditBudgetScreenState extends ConsumerState<EditBudgetScreen> {
  late TextEditingController _amountCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: widget.budget.amount.toString());
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    AppHaptics.mediumImpact();
    final amountText = _amountCtrl.text.trim().replaceAll(',', '');
    final amount = double.tryParse(amountText);

    if (amount == null || amount <= 0) {
      _showSnack('Please enter a valid amount', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final updated = widget.budget.copyWith(amount: amount);
      await ref.read(budgetRepositoryProvider).updateBudget(updated);
      
      ref.invalidate(monthlyBudgetsProvider);
      ref.invalidate(homeBudgetsProvider);
      
      if (mounted) {
        context.pop();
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
    final colors = context.appColors;
    final catName = widget.budget.categoryId == null 
        ? 'Overall (All Categories)' 
        : ref.watch(categoryProvider.notifier).byId(widget.budget.categoryId!).name;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Budget'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: AppRadius.mdAll,
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Category', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(catName, style: AppTextStyles.bodyLg(color: colors.onSurface)),
                  const SizedBox(height: AppSpacing.md),
                  Text('Month', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
                  const SizedBox(height: AppSpacing.xs),
                  Text('${widget.budget.month}/${widget.budget.year}', style: AppTextStyles.bodyLg(color: colors.onSurface)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.headlineLg(color: colors.onSurface),
              decoration: InputDecoration(
                labelText: 'Budget Amount',
                prefixText: '${ref.watch(currencyProvider)} ',
                prefixStyle: AppTextStyles.headlineLg(color: colors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 32),

            ElevatedButton(
              onPressed: _isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
              ),
              child: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}
