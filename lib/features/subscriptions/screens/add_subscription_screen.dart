import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/services/recurring_processor_service.dart';
import '../../../core/utils/money.dart';
import '../providers/subscription_provider.dart';
import '../models/subscription.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/services/notification_service.dart';

class AddSubscriptionScreen extends ConsumerStatefulWidget {
  final Subscription? existing;

  const AddSubscriptionScreen({super.key, this.existing});

  @override
  ConsumerState<AddSubscriptionScreen> createState() => _AddSubscriptionScreenState();
}

class _AddSubscriptionScreenState extends ConsumerState<AddSubscriptionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  
  String? _selectedCategoryId;
  String _billingCycle = 'monthly';
  DateTime _nextRenewalDate = DateTime.now().add(const Duration(days: 30));

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameCtrl.text = widget.existing!.name;
      _amountCtrl.text = widget.existing!.amount.toInputString();
      _selectedCategoryId = widget.existing!.categoryId;
      _billingCycle = widget.existing!.billingCycle;
      _nextRenewalDate = widget.existing!.nextRenewalDate;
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
    final res = await showDatePicker(
      context: context,
      initialDate: _nextRenewalDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: context.appColors.primaryContainer,
                onPrimary: context.appColors.onPrimaryContainer,
                surface: context.appColors.surfaceContainer,
                onSurface: context.appColors.onSurface,
              ),
        ),
        child: child!,
      ),
    );
    if (res != null) {
      AppHaptics.selectionClick();
      setState(() => _nextRenewalDate = res);
    }
  }

  Future<void> _save() async {
    AppHaptics.mediumImpact();
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final sub = Subscription(
        id: widget.existing?.id ?? '',
        userId: ref.read(supabaseClientProvider).auth.currentUser!.id,
        name: _nameCtrl.text.trim(),
        amount: Money.parse(_amountCtrl.text.trim()),
        categoryId: _selectedCategoryId!,
        billingCycle: _billingCycle,
        nextRenewalDate: _nextRenewalDate,
        isActive: widget.existing?.isActive ?? true,
      );

      if (widget.existing != null) {
        await ref.read(subscriptionsProvider.notifier).updateSubscription(sub);
      } else {
        await ref.read(subscriptionsProvider.notifier).addSubscription(sub);
      }
      
      // Process immediately to generate expenses if due
      await ref.read(recurringProcessorProvider).processAll();

      if (mounted) {
        context.pop();
        NotificationService().requestPermissionIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: context.appColors.errorContainer),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New Subscription' : 'Edit Subscription'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                    decoration: const InputDecoration(labelText: 'Name (e.g. Netflix)'),
                    validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _amountCtrl,
                    style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount'),
                    validator: (val) {
                      if (val == null || val.isEmpty) return 'Required';
                      final parsed = Money.tryParse(val);
                      if (parsed == null) return 'Invalid amount';
                      if (!parsed.isPositive) return 'Must be greater than 0';
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  
                  DropdownButtonFormField<String>(
                    initialValue: _billingCycle,
                    dropdownColor: context.appColors.surfaceContainerHigh,
                    decoration: const InputDecoration(labelText: 'Billing Cycle'),
                    items: const [
                      DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                      DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                      DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        AppHaptics.selectionClick();
                        setState(() => _billingCycle = val);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  ListTile(
                    title: Text('Next Renewal', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    trailing: Text(
                      DateFormat('MMM d, yyyy').format(_nextRenewalDate),
                      style: AppTextStyles.bodyLg(color: context.appColors.primary),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.input,
                      side: BorderSide(color: context.appColors.inputBorder),
                    ),
                    tileColor: context.appColors.surfaceContainerLowest,
                    onTap: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  Text('Category', style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant)),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: ref.watch(categoryProvider).map((c) {
                      final selected = _selectedCategoryId == c.id;
                      return ChoiceChip(
                        label: Text(c.name),
                        selected: selected,
                        onSelected: (_) {
                          AppHaptics.selectionClick();
                          setState(() => _selectedCategoryId = c.id);
                        },
                        backgroundColor: context.appColors.surfaceContainerLowest,
                        selectedColor: c.color.withValues(alpha: 0.2),
                        checkmarkColor: c.color,
                        labelStyle: AppTextStyles.labelCaps(
                          color: selected ? c.color : context.appColors.onSurfaceVariant,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.pill,
                          side: BorderSide(color: selected ? c.color : context.appColors.outlineVariant),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.xxl),

                  ElevatedButton(
                    onPressed: _isLoading ? null : _save,
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save Subscription'),
                  ),
                ],
              ),
            ),
    );
  }
}
