import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/press_scale.dart';
import '../providers/category_provider.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          AppHaptics.mediumImpact();
          _showAddCategorySheet(context, ref);
        },
        shape: const CircleBorder(),
        tooltip: 'Add Category',
        child: const Icon(Icons.add_rounded),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(categoryProvider.notifier).refresh(),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: categories.length,
          itemBuilder: (context, index) {
          final cat = categories[index];
          // Only custom categories (those stored in DB with a UUID id) can be deleted
          final isCustom = ref.read(categoryProvider.notifier).isCustomCategory(cat.id);
          return Dismissible(
            key: ValueKey(cat.id),
            direction: isCustom ? DismissDirection.endToStart : DismissDirection.none,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              color: context.appColors.error,
              child: Icon(Icons.delete_rounded, color: context.appColors.onError),
            ),
            confirmDismiss: isCustom ? (_) => _confirmDelete(context, cat.name) : null,
            onDismissed: isCustom
                ? (_) async {
                    try {
                      await ref.read(categoryProvider.notifier).deleteCustomCategory(cat.id);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to delete: $e')),
                        );
                      }
                    }
                  }
                : null,
            child: ListTile(
              leading: Icon(cat.icon, color: cat.color),
              title: Text(cat.name, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
              trailing: isCustom
                  ? const Icon(Icons.swipe_left_rounded, size: 16)
                  : const Icon(Icons.chevron_right_rounded),
              onTap: () {
                AppHaptics.lightImpact();
                _showIconPicker(context, ref, cat.name);
              },
            ),
          );
        },
      ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, String categoryName) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete Category?'),
            content: Text(
              'Deleting "$categoryName" will reassign all its expenses to "Other". This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ctx.appColors.error,
                  foregroundColor: ctx.appColors.onError,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showIconPicker(BuildContext context, WidgetRef ref, String categoryName) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).extension<AppColorsExtension>()!.surfaceContainerHigh,
      builder: (ctx) {
        return _IconPickerSheet(categoryName: categoryName, parentRef: ref);
      },
    );
  }

  void _showAddCategorySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).extension<AppColorsExtension>()!.surfaceContainerHigh,
      builder: (ctx) {
        return _AddCategorySheet(parentRef: ref);
      },
    );
  }
}

class _AddCategorySheet extends StatefulWidget {
  final WidgetRef parentRef;

  const _AddCategorySheet({required this.parentRef});

  @override
  State<_AddCategorySheet> createState() => _AddCategorySheetState();
}

class _AddCategorySheetState extends State<_AddCategorySheet> {
  final _nameCtrl = TextEditingController();
  IconData _selectedIcon = Icons.category_rounded;
  Color? _selectedColor;
  bool _isSaving = false;

  late List<Color> _availableColors;

  final List<IconData> _availableIcons = [
    Icons.fastfood_rounded, Icons.restaurant_rounded, Icons.local_cafe_rounded, Icons.emoji_food_beverage_rounded,
    Icons.directions_car_rounded, Icons.flight_rounded, Icons.train_rounded, Icons.directions_bus_rounded,
    Icons.shopping_bag_rounded, Icons.shopping_cart_rounded, Icons.storefront_rounded, Icons.checkroom_rounded,
    Icons.home_rounded, Icons.house_rounded, Icons.apartment_rounded, Icons.chair_rounded,
    Icons.health_and_safety_rounded, Icons.medical_services_rounded, Icons.fitness_center_rounded, Icons.monitor_heart_rounded,
    Icons.school_rounded, Icons.menu_book_rounded, Icons.science_rounded, Icons.computer_rounded,
    Icons.movie_rounded, Icons.music_note_rounded, Icons.sports_esports_rounded, Icons.celebration_rounded,
    Icons.attach_money_rounded, Icons.account_balance_rounded, Icons.credit_card_rounded, Icons.savings_rounded,
    Icons.pets_rounded, Icons.child_care_rounded, Icons.work_rounded, Icons.card_giftcard_rounded,
    Icons.category_rounded, Icons.star_rounded, Icons.favorite_rounded, Icons.bolt_rounded,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _availableColors = context.appColors.categoryPalettes;
    if (_selectedColor == null && _availableColors.isNotEmpty) {
      _selectedColor = _availableColors.first;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _saveCategory() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a category name')));
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.parentRef.read(categoryProvider.notifier).createCustomCategory(name, _selectedIcon, _selectedColor ?? Colors.blue);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))));
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Text('Create Custom Category', style: AppTextStyles.titleMd(color: colors.onSurface)),
            const SizedBox(height: AppSpacing.lg),
            
            // Name Field
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              style: AppTextStyles.bodyLg(color: colors.onSurface),
              decoration: InputDecoration(
                hintText: 'Category Name (e.g. College)',
                hintStyle: AppTextStyles.bodySm(color: colors.onSurfaceVariant.withValues(alpha: 0.6)),
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: AppRadius.mdAll, borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.all(AppSpacing.md),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Color Picker
            Text('Color', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _availableColors.length,
                separatorBuilder: (context, index) => const SizedBox(width: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final color = _availableColors[index];
                  final isSelected = color == _selectedColor;
                  return PressScale(
                    child: GestureDetector(
                      onTap: () {
                        AppHaptics.selectionClick();
                        setState(() => _selectedColor = color);
                      },
                      child: AnimatedContainer(
                        duration: AppMotion.of(context, AppMotion.fast),
                        curve: AppMotion.curveOf(context, AppMotion.standard),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(color: colors.onSurface, width: 2.5)
                              : null,
                        ),
                        child: isSelected
                            ? Icon(Icons.check_rounded,
                                color: colors.onPrimaryContainer)
                            : null,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Icon Picker
            Text('Icon', style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 200,
              child: GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  crossAxisSpacing: AppSpacing.sm,
                  mainAxisSpacing: AppSpacing.sm,
                ),
                itemCount: _availableIcons.length,
                itemBuilder: (context, index) {
                  final icon = _availableIcons[index];
                  final isSelected = icon == _selectedIcon;
                  return PressScale(
                    child: InkWell(
                      onTap: () {
                        AppHaptics.selectionClick();
                        setState(() => _selectedIcon = icon);
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: AnimatedContainer(
                        duration: AppMotion.of(context, AppMotion.fast),
                        curve: AppMotion.curveOf(context, AppMotion.standard),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.primaryContainer
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          icon,
                          color: isSelected
                              ? colors.onPrimaryContainer
                              : colors.primary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            if (_isSaving)
              const Center(child: CircularProgressIndicator())
            else
              FilledButton(
                onPressed: _saveCategory,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonLarge),
                ),
                child: Text('Save Category', style: AppTextStyles.titleMd(color: colors.onPrimaryContainer)),
              ),
          ],
        ),
        ),
      ),
    );
  }
}

class _IconPickerSheet extends StatefulWidget {
  final String categoryName;
  final WidgetRef parentRef;

  const _IconPickerSheet({required this.categoryName, required this.parentRef});

  @override
  State<_IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<_IconPickerSheet> {
  final List<IconData> _availableIcons = [
    Icons.fastfood_rounded, Icons.restaurant_rounded, Icons.local_cafe_rounded, Icons.emoji_food_beverage_rounded,
    Icons.directions_car_rounded, Icons.flight_rounded, Icons.train_rounded, Icons.directions_bus_rounded,
    Icons.shopping_bag_rounded, Icons.shopping_cart_rounded, Icons.storefront_rounded, Icons.checkroom_rounded,
    Icons.home_rounded, Icons.house_rounded, Icons.apartment_rounded, Icons.chair_rounded,
    Icons.health_and_safety_rounded, Icons.medical_services_rounded, Icons.fitness_center_rounded, Icons.monitor_heart_rounded,
    Icons.school_rounded, Icons.menu_book_rounded, Icons.science_rounded, Icons.computer_rounded,
    Icons.movie_rounded, Icons.music_note_rounded, Icons.sports_esports_rounded, Icons.celebration_rounded,
    Icons.attach_money_rounded, Icons.account_balance_rounded, Icons.credit_card_rounded, Icons.savings_rounded,
    Icons.pets_rounded, Icons.child_care_rounded, Icons.work_rounded, Icons.card_giftcard_rounded,
    Icons.category_rounded, Icons.star_rounded, Icons.favorite_rounded, Icons.bolt_rounded,
  ];

  bool _isSaving = false;

  void _selectIcon(IconData icon) async {
    setState(() => _isSaving = true);
    try {
      await widget.parentRef.read(categoryProvider.notifier).updateCategoryIcon(widget.categoryName, icon);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update icon: $e')));
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Select icon for ${widget.categoryName}', style: AppTextStyles.titleMd(color: colors.onSurface)),
            const SizedBox(height: AppSpacing.md),
            if (_isSaving)
              const Center(child: CircularProgressIndicator())
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  crossAxisSpacing: AppSpacing.sm,
                  mainAxisSpacing: AppSpacing.sm,
                ),
                itemCount: _availableIcons.length,
                itemBuilder: (context, index) {
                  final icon = _availableIcons[index];
                  return InkWell(
                    onTap: () => _selectIcon(icon),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, color: colors.primary),
                    ),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
