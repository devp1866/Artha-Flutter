import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/router/app_router.dart';
import '../../categories/providers/category_provider.dart';

import '../../../core/services/recurring_processor_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/recurring_expense.dart';
import '../providers/recurring_expense_provider.dart';

class AddRecurringExpenseScreen extends ConsumerStatefulWidget {
  const AddRecurringExpenseScreen({super.key});

  @override
  ConsumerState<AddRecurringExpenseScreen> createState() => _AddRecurringExpenseScreenState();
}

class _AddRecurringExpenseScreenState extends ConsumerState<AddRecurringExpenseScreen> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  String? _selectedCategoryId;
  String _frequency = 'monthly';
  DateTime _nextDate = DateTime.now().add(const Duration(days: 1));
  bool _isSaving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    AppHaptics.lightImpact();
    final date = await showDatePicker(
      context: context,
      initialDate: _nextDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
    );
    if (date != null) {
      AppHaptics.selectionClick();
      setState(() => _nextDate = date);
    }
  }

  Future<void> _save() async {
    AppHaptics.mediumImpact();
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack('Please enter a name', isError: true);
      return;
    }
    final amountText = _amountCtrl.text.trim().replaceAll(',', '');
    final amount = double.tryParse(amountText);
    if (amount == null || amount <= 0) {
      _showSnack('Please enter a valid amount', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
      if (userId == null) throw Exception('Not logged in');

      final expense = RecurringExpense(
        id: '',
        userId: userId,
        name: name,
        categoryId: _selectedCategoryId,
        amount: amount,
        frequency: _frequency,
        nextDate: _nextDate,
        createdAt: DateTime.now(),
      );

      await ref.read(recurringExpenseRepositoryProvider).insert(expense);
      ref.invalidate(recurringExpensesProvider);
      
      // Process immediately to generate expenses if due
      await ref.read(recurringProcessorProvider).processAll();
      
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
        title: const Text('Add Recurring Expense'),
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
            // Name
            TextField(
              controller: _nameCtrl,
              style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
              decoration: const InputDecoration(labelText: 'Name (e.g. Netflix, Rent)'),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Amount
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.headlineLg(color: context.appColors.onSurface),
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '\$ ',
                prefixStyle: AppTextStyles.headlineLg(color: context.appColors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Category
            DropdownButtonFormField<String?>(
              initialValue: _selectedCategoryId,
              decoration: const InputDecoration(labelText: 'Category (Optional)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('None')),
                ...ref.watch(categoryProvider).map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
              ],
              onChanged: (v) {
                AppHaptics.selectionClick();
                setState(() => _selectedCategoryId = v);
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            // Frequency
            DropdownButtonFormField<String>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: const [
                DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
              ],
              onChanged: (v) {
                AppHaptics.selectionClick();
                setState(() => _frequency = v!);
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            // Next Date
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Next Occurrence'),
              subtitle: Text(DateFormat.yMMMd().format(_nextDate)),
              trailing: const Icon(Icons.calendar_today_rounded),
              onTap: _pickDate,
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
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
