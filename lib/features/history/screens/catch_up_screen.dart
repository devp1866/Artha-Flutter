import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/math_evaluator.dart';
import '../../../core/utils/money.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../providers/catch_up_provider.dart';

class CatchUpScreen extends ConsumerStatefulWidget {
  const CatchUpScreen({super.key});

  @override
  ConsumerState<CatchUpScreen> createState() => _CatchUpScreenState();
}

class _CatchUpScreenState extends ConsumerState<CatchUpScreen> {
  late DateTime _selectedDate;
  late final List<DateTime> _dayShortcuts;

  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _amountFocusNode = FocusNode();

  String? _selectedCategoryId;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Build 5 past day shortcuts (Yesterday, 2 days ago, etc.)
    _dayShortcuts = List.generate(5, (i) {
      final d = now.subtract(Duration(days: i + 1));
      return DateTime(d.year, d.month, d.day);
    });
    _selectedDate = _dayShortcuts.first;

    // Default category to the first available category
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final categories = ref.read(categoryProvider);
      if (categories.isNotEmpty && _selectedCategoryId == null) {
        setState(() => _selectedCategoryId = categories.first.id);
      }
      _amountFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickCustomDate() async {
    AppHaptics.selectionClick();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: now.subtract(const Duration(days: 1)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: context.appColors.primaryContainer,
                onPrimary: context.appColors.onPrimaryContainer,
                surface: context.appColors.surfaceContainerHigh,
              ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      final normalized = DateTime(picked.year, picked.month, picked.day);
      setState(() {
        _selectedDate = normalized;
        if (!_dayShortcuts.any((d) =>
            d.year == normalized.year &&
            d.month == normalized.month &&
            d.day == normalized.day)) {
          _dayShortcuts.insert(0, normalized);
        }
      });
    }
  }

  Future<void> _logExpense() async {
    final text = _amountCtrl.text.trim().replaceAll(',', '');
    if (text.isEmpty) return;

    final evaluated = MathEvaluator.evaluateMoney(text);
    if (evaluated == null || !evaluated.isPositive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Enter a valid amount'),
          backgroundColor: context.appColors.errorContainer,
        ),
      );
      return;
    }

    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;

    final categories = ref.read(categoryProvider);
    final categoryId = _selectedCategoryId ??
        (categories.isNotEmpty ? categories.first.id : 'general');

    setState(() => _isSaving = true);
    AppHaptics.mediumImpact();

    try {
      final repo = ref.read(expenseRepositoryProvider);
      final note = _noteCtrl.text.trim();

      await repo.insert(
        Expense(
          id: '',
          userId: userId,
          categoryId: categoryId,
          amount: evaluated,
          date: _selectedDate,
          note: note.isEmpty ? null : note,
          createdAt: DateTime.now(),
          tags: const [],
        ),
      );

      // Refresh providers
      ref.read(expenseDataVersionProvider.notifier).state++;
      ref.invalidate(allExpensesProvider);
      ref.invalidate(monthlyExpensesProvider);
      NotificationService().calculateAndScheduleWeeklyDigest(ref);

      // Clear input fields and refocus
      _amountCtrl.clear();
      _noteCtrl.clear();
      _amountFocusNode.requestFocus();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Logged ${formatCurrency(evaluated, ref.read(currencyProvider))} for ${DateFormat('MMM d').format(_selectedDate)}!',
            ),
            duration: const Duration(milliseconds: 1400),
            backgroundColor: context.appColors.secondaryContainer,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to log expense: $e'),
            backgroundColor: context.appColors.errorContainer,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    AppHaptics.lightImpact();
    final repo = ref.read(expenseRepositoryProvider);
    await repo.delete(expense.id, userId: expense.userId);
    ref.read(expenseDataVersionProvider.notifier).state++;
    ref.invalidate(allExpensesProvider);
    ref.invalidate(monthlyExpensesProvider);
  }

  String _getDayLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(date).inDays;

    if (diff == 1) return 'Yesterday';
    if (diff == 2) return '2 Days Ago';
    if (diff == 3) return '3 Days Ago';
    return DateFormat('EEE, MMM d').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencyProvider);
    final categories = ref.watch(categoryProvider);
    final dayExpenses = ref.watch(expensesForDateProvider(_selectedDate));
    final dayTotal = Money.sum(dayExpenses.map((e) => e.amount));

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        title: Column(
          children: [
            Text(
              'Catch-Up Mode',
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
            Text(
              'Quick multi-day back-logging',
              style: AppTextStyles.bodySm(
                color: context.appColors.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: () {
              AppHaptics.lightImpact();
              context.pop();
            },
            child: Text(
              'Done',
              style: AppTextStyles.titleMd(color: context.appColors.primary)
                  .copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isTightHeight = constraints.maxHeight < 360;

          final shortcutsHeader = Container(
            padding: EdgeInsets.symmetric(
              vertical: isTightHeight ? AppSpacing.xs : AppSpacing.sm,
            ),
            color: context.appColors.surfaceContainerLow,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  ..._dayShortcuts.map((date) {
                    final isSelected = date.year == _selectedDate.year &&
                        date.month == _selectedDate.month &&
                        date.day == _selectedDate.day;
                    final count = ref
                        .watch(expensesForDateProvider(date))
                        .length;

                    return Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: ChoiceChip(
                        label: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _getDayLabel(date),
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            Text(
                              count > 0 ? '$count logged' : 'Empty',
                              style: TextStyle(
                                fontSize: 10,
                                color: isSelected
                                    ? context.appColors.onPrimaryContainer
                                    : (count > 0
                                        ? context.appColors.secondary
                                        : context.appColors.onSurfaceVariant
                                            .withValues(alpha: 0.6)),
                              ),
                            ),
                          ],
                        ),
                        selected: isSelected,
                        onSelected: (val) {
                          if (val) {
                            AppHaptics.selectionClick();
                            setState(() => _selectedDate = date);
                          }
                        },
                        selectedColor: context.appColors.primaryContainer,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? context.appColors.onPrimaryContainer
                              : context.appColors.onSurface,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.mdAll,
                          side: BorderSide(
                            color: isSelected
                                ? context.appColors.primary
                                : context.appColors.cardBorder,
                          ),
                        ),
                      ),
                    );
                  }),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: const Text('Other Date'),
                    onPressed: _pickCustomDate,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.mdAll,
                      side: BorderSide(color: context.appColors.outlineVariant),
                    ),
                  ),
                ],
              ),
            ),
          );

          final summaryHeader = Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            color: context.appColors.surfaceContainerLowest,
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_note_rounded,
                        size: 18,
                        color: context.appColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          DateFormat('EEEE, MMM d, yyyy').format(_selectedDate),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySm(
                            color: context.appColors.onSurface,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  dayTotal.isPositive
                      ? 'Total: ${formatCurrency(dayTotal, currency)}'
                      : '0 expenses',
                  maxLines: 1,
                  style: AppTextStyles.bodySm(
                    color: dayTotal.isPositive
                        ? context.appColors.primary
                        : context.appColors.onSurfaceVariant,
                  ).copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          );

          final loggerTray = Container(
            padding: EdgeInsets.all(
              isTightHeight ? AppSpacing.sm : AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: context.appColors.surfaceContainerHigh,
              borderRadius: BorderRadius.only(
                topLeft: AppRadius.lg,
                topRight: AppRadius.lg,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Amount & Note row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _amountCtrl,
                          focusNode: _amountFocusNode,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d+\.?\d{0,2}')),
                          ],
                          style: AppTextStyles.titleMd(
                            color: context.appColors.onSurface,
                          ).copyWith(fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            hintText: 'Amount',
                            prefixText: '$currency ',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.sm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.mdAll,
                              borderSide: BorderSide(
                                  color: context.appColors.outlineVariant),
                            ),
                          ),
                          onSubmitted: (_) => _logExpense(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _noteCtrl,
                          style: AppTextStyles.bodySm(
                            color: context.appColors.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Note (optional)',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.sm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.mdAll,
                              borderSide: BorderSide(
                                  color: context.appColors.outlineVariant),
                            ),
                          ),
                          onSubmitted: (_) => _logExpense(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: AppSpacing.xs),
                      itemBuilder: (context, idx) {
                        final cat = categories[idx];
                        final isSelected = _selectedCategoryId == cat.id;

                        return ChoiceChip(
                          avatar: Icon(
                            cat.icon,
                            size: 14,
                            color: isSelected
                                ? context.appColors.onPrimaryContainer
                                : cat.color,
                          ),
                          label: Text(cat.name),
                          selected: isSelected,
                          onSelected: (val) {
                            if (val) {
                              AppHaptics.selectionClick();
                              setState(() => _selectedCategoryId = cat.id);
                            }
                          },
                          selectedColor: context.appColors.primaryContainer,
                          labelStyle: AppTextStyles.bodySm(
                            color: isSelected
                                ? context.appColors.onPrimaryContainer
                                : context.appColors.onSurface,
                          ).copyWith(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.pill,
                            side: BorderSide(
                              color: isSelected
                                  ? context.appColors.primary
                                  : context.appColors.cardBorder,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.icon(
                    onPressed: _isSaving ? null : _logExpense,
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        vertical: isTightHeight ? 10 : AppSpacing.md,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.buttonLarge,
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.flash_on_rounded, size: 20),
                    label: Text(
                      'Log & Add Next',
                      style: AppTextStyles.labelLg(
                        color: context.appColors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

          if (isTightHeight) {
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  shortcutsHeader,
                  summaryHeader,
                  const Divider(height: 1),
                  loggerTray,
                ],
              ),
            );
          }

          return Column(
            children: [
              shortcutsHeader,
              summaryHeader,
              const Divider(height: 1),
              Expanded(
                child: SmoothStateSwitcher(
                  alignment: Alignment.topCenter,
                  child: dayExpenses.isEmpty
                      ? Center(
                          key: ValueKey('empty_$_selectedDate'),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.post_add_rounded,
                                  size: 48,
                                  color: context.appColors.onSurfaceVariant
                                      .withValues(alpha: 0.4),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'No expenses logged for this day yet',
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.titleMd(
                                    color: context.appColors.onSurface,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Enter amount & tap category below to rapidly catch up!',
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.bodySm(
                                    color: context.appColors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          key: ValueKey('list_$_selectedDate'),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: dayExpenses.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (context, idx) {
                            final item = dayExpenses[idx];
                            final cat = categories.firstWhere(
                              (c) => c.id == item.categoryId,
                              orElse: () => categories.first,
                            );

                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: context.appColors.surfaceContainer,
                                borderRadius: AppRadius.mdAll,
                                border: Border.all(
                                  color: context.appColors.cardBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor:
                                        cat.color.withValues(alpha: 0.2),
                                    child: Icon(
                                      cat.icon,
                                      size: 16,
                                      color: cat.color,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cat.name,
                                          style: AppTextStyles.bodyLg(
                                            color: context.appColors.onSurface,
                                          ).copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (item.note != null &&
                                            item.note!.isNotEmpty)
                                          Text(
                                            item.note!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.bodySm(
                                              color: context
                                                  .appColors.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    formatCurrency(item.amount, currency),
                                    style: AppTextStyles.dataMono(
                                      color: context.appColors.onSurface,
                                    ).copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    color: context.appColors.error,
                                    tooltip: 'Delete',
                                    onPressed: () => _deleteExpense(item),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
              loggerTray,
            ],
          );
        },
      ),
    );
  }
}
