import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';

class AddExpenseScreen extends ConsumerStatefulWidget {
  /// If non-null, we're editing an existing expense.
  final Expense? existing;

  const AddExpenseScreen({super.key, this.existing});

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _customCategoryCtrl = TextEditingController();
  late String _selectedCategoryId;
  late DateTime _selectedDate;
  bool _isSaving = false;


  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _amountCtrl.text = widget.existing!.amount.toStringAsFixed(2);
      _noteCtrl.text = widget.existing!.note ?? '';
      _selectedCategoryId = widget.existing!.categoryId;
      _selectedDate = widget.existing!.date;
      // If editing a custom category, pre-fill the custom field
      if (AppCategories.all.every((c) => c.id != _selectedCategoryId)) {
        _customCategoryCtrl.text = _selectedCategoryId;
        _selectedCategoryId = 'other'; // show Other button selected
      }
    } else {
      _selectedCategoryId = AppCategories.all.first.id;
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _customCategoryCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  String? _validateAmount() {
    final text = _amountCtrl.text.trim().replaceAll(',', '');
    if (text.isEmpty) return 'Amount is required';
    final val = double.tryParse(text);
    if (val == null) return 'Enter a valid number';
    if (val <= 0) return 'Amount must be greater than 0';
    return null;
  }

  bool _isDateValid() {
    final today = DateTime.now();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    return _selectedDate.isBefore(tomorrow);
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    final amountError = _validateAmount();
    if (amountError != null) {
      _showSnack(amountError, isError: true);
      return;
    }
    if (!_isDateValid()) {
      _showSnack('Date cannot be in the future.', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
      if (userId == null) throw Exception('Not signed in');

      final amount = double.parse(_amountCtrl.text.trim().replaceAll(',', ''));
      final repo = ref.read(expenseRepositoryProvider);

      // Resolve category: use custom label when "other" + custom text is set
      final customLabel = _customCategoryCtrl.text.trim();
      final effectiveCategoryId = (_selectedCategoryId == 'other' && customLabel.isNotEmpty)
          ? customLabel
          : _selectedCategoryId;

      if (widget.existing != null) {
        await repo.update(
          widget.existing!.copyWith(
            categoryId: effectiveCategoryId,
            amount: amount,
            date: _selectedDate,
            note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          ),
        );
      } else {
        await repo.insert(
          Expense(
            id: '',
            userId: userId,
            categoryId: effectiveCategoryId,
            amount: amount,
            date: _selectedDate,
            note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
            createdAt: DateTime.now(),
          ),
        );
      }

      // Invalidate so Home & History refresh
      // ignore: unused_result
      ref.invalidate(monthlyExpensesProvider);
      // ignore: unused_result
      ref.invalidate(allExpensesProvider);

      if (!mounted) return;
      _showSnack(
        widget.existing != null ? 'Expense updated!' : 'Expense saved!',
        isError: false,
      );
      await Future.delayed(const Duration(milliseconds: 600));
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Error: ${e.toString()}', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? AppColors.errorContainer : AppColors.secondaryContainer,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Date picker
  // ---------------------------------------------------------------------------

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.primaryContainer,
                onPrimary: AppColors.onPrimaryContainer,
                surface: AppColors.surfaceContainerHigh,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: Text(isEditing ? 'Edit Expense' : 'Add Expense'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, 120,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Amount input ─────────────────────────────────────
                  _AmountSection(
                    controller: _amountCtrl,
                    selectedDate: _selectedDate,
                    onDateTap: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.stackGap),

                  // ── Category grid ────────────────────────────────────
                  _CategoryGrid(
                    selected: _selectedCategoryId,
                    onSelect: (id) {
                      setState(() {
                        _selectedCategoryId = id;
                        if (id != 'other') _customCategoryCtrl.clear();
                      });
                    },
                  ),

                  // ── Custom category field (visible only for "Other") ──
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    child: _selectedCategoryId == 'other'
                        ? Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.md),
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainer,
                                borderRadius: AppRadius.lgAll,
                                border: Border.all(
                                  color: AppColors.primaryContainer.withValues(alpha: 0.50),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.edit_rounded,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: TextField(
                                      controller: _customCategoryCtrl,
                                      autofocus: true,
                                      style: AppTextStyles.bodyLg(color: AppColors.onSurface),
                                      decoration: InputDecoration(
                                        hintText: 'e.g. Gym, Rent, Petrol…',
                                        hintStyle: AppTextStyles.bodySm(
                                          color: AppColors.onSurfaceVariant.withValues(alpha: 0.60),
                                        ),
                                        filled: false,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(height: AppSpacing.stackGap),

                  // ── Note ─────────────────────────────────────────────
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainer,
                      borderRadius: AppRadius.lgAll,
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Icon(
                            Icons.notes_rounded,
                            color: AppColors.onSurfaceVariant,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _noteCtrl,
                            maxLines: 2,
                            style: AppTextStyles.bodySm(color: AppColors.onSurface),
                            decoration: InputDecoration(
                              hintText: 'Add note (optional)',
                              hintStyle: AppTextStyles.bodySm(
                                color: AppColors.onSurfaceVariant.withValues(alpha: 0.50),
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),

      // ── Save button pinned to bottom ──────────────────────────────────
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: AppRadius.buttonLarge,
              boxShadow: AppTheme.indigoGlowShadow,
            ),
            child: FilledButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onPrimaryContainer,
                      ),
                    )
                  : Text(
                      isEditing ? 'Update Expense' : 'Save Expense',
                      style: AppTextStyles.titleMd(color: AppColors.onPrimaryContainer),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Amount section — big centered input + date pill
// =============================================================================

class _AmountSection extends StatelessWidget {
  final TextEditingController controller;
  final DateTime selectedDate;
  final VoidCallback onDateTap;

  const _AmountSection({
    required this.controller,
    required this.selectedDate,
    required this.onDateTap,
  });

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('EEE, MMM d').format(selectedDate);
    final isToday = DateFormat('yyyy-MM-dd').format(selectedDate) ==
        DateFormat('yyyy-MM-dd').format(DateTime.now());

    return Column(
      children: [
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '\$',
              style: AppTextStyles.headlineLg(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(width: 4),
            IntrinsicWidth(
              child: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                ],
                style: AppTextStyles.dataMonoHero(color: AppColors.onSurface),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: '0.00',
                  hintStyle: AppTextStyles.dataMonoHero(
                    color: AppColors.outlineVariant,
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  constraints: const BoxConstraints(minWidth: 120),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        GestureDetector(
          onTap: onDateTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: AppRadius.pill,
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  isToday ? 'Today, ${DateFormat('MMM d').format(selectedDate)}' : dateLabel,
                  style: AppTextStyles.bodySm(color: AppColors.onSurface),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 18,
                  color: AppColors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Category grid
// =============================================================================

class _CategoryGrid extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;

  const _CategoryGrid({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CATEGORY',
            style: AppTextStyles.labelCaps(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
              childAspectRatio: 0.85,
            ),
            itemCount: AppCategories.all.length,
            itemBuilder: (context, i) {
              final cat = AppCategories.all[i];
              final isSelected = cat.id == selected;
              return _CategoryButton(
                cat: cat,
                isSelected: isSelected,
                onTap: () => onSelect(cat.id),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  final AppCategory cat;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryButton({
    required this.cat,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryContainer : Colors.transparent,
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: isSelected
                ? AppColors.primaryContainer
                : AppColors.outlineVariant.withValues(alpha: 0.30),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? AppColors.onPrimaryContainer.withValues(alpha: 0.15)
                    : AppColors.surfaceContainerHigh,
              ),
              child: Icon(
                cat.icon,
                size: 22,
                color: isSelected ? AppColors.onPrimaryContainer : cat.color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              cat.name,
              style: AppTextStyles.labelCaps(
                color: isSelected
                    ? AppColors.onPrimaryContainer
                    : AppColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
