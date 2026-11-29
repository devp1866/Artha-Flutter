import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/recurring_processor_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../categories/providers/category_provider.dart';
import '../models/recurring_expense.dart';
import '../providers/recurring_expense_provider.dart';

class AddRecurringExpenseScreen extends ConsumerStatefulWidget {
  final RecurringExpense? existing;

  const AddRecurringExpenseScreen({super.key, this.existing});

  @override
  ConsumerState<AddRecurringExpenseScreen> createState() =>
      _AddRecurringExpenseScreenState();
}

class _AddRecurringExpenseScreenState
    extends ConsumerState<AddRecurringExpenseScreen> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  String? _selectedCategoryId;
  String _frequency = 'monthly';
  DateTime _nextDate = DateTime.now().add(const Duration(days: 1));
  bool _isActive = true;
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _amountCtrl.text = e.amount == e.amount.roundToDouble()
          ? e.amount.toInt().toString()
          : e.amount.toStringAsFixed(2);
      _selectedCategoryId = e.categoryId;
      _frequency = e.frequency;
      _nextDate = e.nextDate;
      _isActive = e.isActive;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    AppHaptics.lightImpact();
    final firstAllowed = _isEditing ? DateTime(2020) : DateTime.now();
    final initial =
        _nextDate.isBefore(firstAllowed) ? firstAllowed : _nextDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstAllowed,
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

      final repo = ref.read(recurringExpenseRepositoryProvider);
      if (_isEditing) {
        final updated = widget.existing!.copyWith(
          name: name,
          categoryId: _selectedCategoryId,
          clearCategoryId: _selectedCategoryId == null,
          amount: amount,
          frequency: _frequency,
          nextDate: _nextDate,
          isActive: _isActive,
        );
        await repo.update(updated);
      } else {
        final expense = RecurringExpense(
          id: '',
          userId: userId,
          name: name,
          categoryId: _selectedCategoryId,
          amount: amount,
          frequency: _frequency,
          nextDate: _nextDate,
          isActive: _isActive,
          createdAt: DateTime.now(),
        );
        await repo.insert(expense);
      }

      ref.invalidate(recurringExpensesProvider);

      // Process immediately to generate expenses if active and due
      if (_isActive) {
        await ref.read(recurringProcessorProvider).processAll();
      }

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.settings);
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError
            ? context.appColors.error
            : context.appColors.primaryContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final currencySymbol = getCurrencySymbol(currencyCode);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Recurring Expense' : 'Add Recurring Expense',
        ),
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
            TextField(
              controller: _nameCtrl,
              style: AppTextStyles.bodyLg(color: colors.onSurface),
              decoration:
                  const InputDecoration(labelText: 'Name (e.g. Netflix, Rent)'),
            ),
            const SizedBox(height: AppSpacing.lg),

            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.headlineLg(color: colors.onSurface),
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '$currencySymbol ',
                prefixStyle:
                    AppTextStyles.headlineLg(color: colors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            DropdownButtonFormField<String?>(
              initialValue: _selectedCategoryId,
              decoration:
                  const InputDecoration(labelText: 'Category (Optional)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('None')),
                ...ref
                    .watch(categoryProvider)
                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
              ],
              onChanged: (v) {
                AppHaptics.selectionClick();
                setState(() => _selectedCategoryId = v);
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            DropdownButtonFormField<String>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: const [
                DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
              ],
              onChanged: (v) {
                if (v == null) return;
                AppHaptics.selectionClick();
                setState(() => _frequency = v);
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Next Occurrence'),
              subtitle: Text(DateFormat.yMMMd().format(_nextDate)),
              trailing: const Icon(Icons.calendar_today_rounded),
              onTap: _pickDate,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active Schedule'),
              subtitle: Text(
                _isActive
                    ? 'Auto-logs expense on due date'
                    : 'Paused — no future auto-logs until resumed',
                style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              ),
              value: _isActive,
              onChanged: (val) {
                AppHaptics.selectionClick();
                setState(() => _isActive = val);
              },
            ),
            const SizedBox(height: 28),

            ElevatedButton(
              onPressed: _isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEditing ? 'Update Recurring' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
