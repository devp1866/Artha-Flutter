import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../categories/providers/category_provider.dart';
import '../models/expense_preset.dart';
import '../providers/expense_preset_provider.dart';

class QuickPresetStrip extends ConsumerWidget {
  final ValueChanged<ExpensePreset>? onSelectPreset;
  final bool showHeader;
  final bool allowQuickLog;

  const QuickPresetStrip({
    super.key,
    this.onSelectPreset,
    this.showHeader = true,
    this.allowQuickLog = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presets = ref.watch(expensePresetsProvider);
    final currencyCode = ref.watch(currencyProvider);
    final categories = ref.watch(categoryProvider);

    if (presets.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: context.appColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'FREQUENT & PRESETS',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => _showAddPresetDialog(context, ref),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                  ),
                  child: Text(
                    '+ PIN NEW',
                    style: AppTextStyles.labelCaps(
                      color: context.appColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            itemCount: presets.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, index) {
              final preset = presets[index];
              final category = categories.firstWhere(
                (c) => c.id == preset.categoryId,
                orElse: () => AppCategories.customFallback(preset.categoryId),
              );

              return _PresetChip(
                preset: preset,
                category: category,
                currencyCode: currencyCode,
                onTap: () {
                  AppHaptics.lightImpact();
                  if (onSelectPreset != null) {
                    onSelectPreset!(preset);
                  } else if (allowQuickLog) {
                    _confirmAndQuickLog(context, ref, preset, currencyCode);
                  }
                },
                onLongPress: preset.isCustom
                    ? () => _showDeleteCustomPresetDialog(context, ref, preset)
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }

  void _confirmAndQuickLog(
    BuildContext context,
    WidgetRef ref,
    ExpensePreset preset,
    String currencyCode,
  ) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: context.appColors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.bolt_rounded,
                    color: context.appColors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '1-Tap Quick Log',
                        style: AppTextStyles.titleMd(
                          color: context.appColors.onSurface,
                        ),
                      ),
                      Text(
                        'Log ${preset.title} for ${formatCurrency(preset.amount, currencyCode)} now?',
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Log Expense'),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      AppHaptics.mediumImpact();
                      await ref
                          .read(expensePresetsProvider.notifier)
                          .quickLogPreset(preset);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Logged ${preset.title} (${formatCurrency(preset.amount, currencyCode)})'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

  void _showDeleteCustomPresetDialog(
    BuildContext context,
    WidgetRef ref,
    ExpensePreset preset,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Preset?'),
        content: Text('Remove "${preset.title}" from your pinned presets?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () {
              ref.read(expensePresetsProvider.notifier).removeCustomPreset(preset.id);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showAddPresetDialog(BuildContext context, WidgetRef ref) {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final categories = ref.read(categoryProvider);
    String selectedCatId = categories.isNotEmpty ? categories.first.id : 'food';

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.lg,
            ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pin New Quick Preset',
                style: AppTextStyles.titleMd(color: context.appColors.onSurface),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Quick presets appear in Add Expense and Home for 1-tap logging.',
                style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Title / Note',
                  hintText: 'e.g. Morning Coffee, Subway Pass',
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  hintText: '0.00',
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: selectedCatId,
                decoration: InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
                items: categories.map((cat) {
                  return DropdownMenuItem(
                    value: cat.id,
                    child: Row(
                      children: [
                        Icon(cat.icon, size: 18, color: cat.color),
                        const SizedBox(width: AppSpacing.sm),
                        Text(cat.name),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setSheetState(() => selectedCatId = val);
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () {
                  final title = titleCtrl.text.trim();
                  final amount = Money.tryParse(amountCtrl.text);
                  if (title.isEmpty || amount == null || !amount.isPositive) return;

                  ref.read(expensePresetsProvider.notifier).addCustomPreset(
                        title: title,
                        amount: amount,
                        categoryId: selectedCatId,
                      );
                  Navigator.pop(ctx);
                },
                child: const Text('Save & Pin Preset'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
}

class _PresetChip extends StatelessWidget {
  final ExpensePreset preset;
  final AppCategory category;
  final String currencyCode;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _PresetChip({
    required this.preset,
    required this.category,
    required this.currencyCode,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final formatted = formatCurrency(preset.amount, currencyCode);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: AppRadius.pill,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainerHigh,
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: preset.isCustom
                ? context.appColors.primary.withValues(alpha: 0.4)
                : context.appColors.cardBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              category.icon,
              size: 15,
              color: category.color,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              preset.title,
              style: AppTextStyles.bodySm(
                color: context.appColors.onSurface,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                formatted,
                style: AppTextStyles.labelCaps(
                  color: context.appColors.primary,
                ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
            if (preset.isCustom) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.push_pin_rounded,
                size: 11,
                color: context.appColors.primary.withValues(alpha: 0.7),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
