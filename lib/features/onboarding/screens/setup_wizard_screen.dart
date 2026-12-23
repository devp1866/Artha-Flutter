import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/user_provider.dart';
import '../../../core/utils/money.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../analytics/models/budget.dart';
import '../../analytics/providers/budget_provider.dart';

class SetupWizardScreen extends ConsumerStatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  ConsumerState<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends ConsumerState<SetupWizardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _budgetController = TextEditingController();
  String _selectedCurrency = 'USD';
  bool _isSaving = false;

  final List<String> _currencies = supportedCurrencies;

  @override
  void initState() {
    super.initState();
    _selectedCurrency = inferCurrencyFromLocale(
      WidgetsBinding.instance.platformDispatcher.locale,
    );
  }

  Future<void> _completeSetup() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    setState(() => _isSaving = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final name = _nameController.text.trim();
      await prefs.setString('user_name', name);
      ref.read(displayNameProvider.notifier).state = name;
      ref.invalidate(userNameProvider);

      await ref.read(currencyProvider.notifier).setCurrency(_selectedCurrency);

      // If user supplied a monthly budget target, persist it cleanly for the current month
      final budgetVal = Money.tryParse(_budgetController.text);
      if (budgetVal != null && budgetVal.isPositive) {
        final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
        if (userId != null) {
          final now = DateTime.now();
          try {
            await ref.read(budgetRepositoryProvider).insertBudget(
                  Budget(
                    id: '',
                    userId: userId,
                    categoryId: null,
                    amount: budgetVal,
                    month: now.month,
                    year: now.year,
                  ),
                );
            ref.invalidate(homeBudgetsProvider);
            ref.invalidate(monthlyBudgetsProvider);
          } catch (_) {
            // Non-blocking if offline during initial setup
          }
        }
      }

      await prefs.setBool('has_seen_onboarding', true);

      if (mounted) {
        context.go(AppRoutes.home);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final symbol = getCurrencySymbol(_selectedCurrency);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Let\'s set you up'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              Text(
                'Personalize your experience',
                style: AppTextStyles.titleMd(color: colors.onSurface),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),

              // Name
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'What should we call you?',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter your name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Currency
              DropdownButtonFormField<String>(
                initialValue: _selectedCurrency,
                decoration: InputDecoration(
                  labelText: 'Primary Currency',
                  prefixIcon: const Icon(Icons.payments_outlined),
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
                items: _currencies.map((c) {
                  return DropdownMenuItem(value: c, child: Text(c));
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedCurrency = val);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Optional Monthly Budget Goal (replaces unused initial_balance)
              TextFormField(
                controller: _budgetController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Monthly Spending Limit (Optional)',
                  hintText: 'e.g. 25000 (leave blank to skip)',
                  prefixText: '$symbol ',
                  prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                  border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                ),
                validator: (val) {
                  final text = val?.trim().replaceAll(',', '') ?? '';
                  if (text.isEmpty) return null;
                  final parsed = double.tryParse(text);
                  if (parsed == null || parsed < 0) {
                    return 'Enter a valid positive amount';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.xl * 2),

              FilledButton(
                onPressed: _isSaving ? null : _completeSetup,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Finish Setup',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
