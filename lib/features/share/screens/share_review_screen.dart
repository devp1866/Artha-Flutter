import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/share_inbox_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/transaction_text_parser.dart';
import '../../accounts/providers/account_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../incomes/models/income.dart';
import '../../incomes/providers/income_provider.dart';
import '../../incomes/repositories/income_repository.dart';

/// Pre-filled review screen for Android "Share to Artha" text & UPI
/// screenshots. Never auto-saves, warns about duplicates, and always deletes
/// temporary image files when finished.
class ShareReviewScreen extends ConsumerStatefulWidget {
  final SharedInboxItem item;

  const ShareReviewScreen({super.key, required this.item});

  @override
  ConsumerState<ShareReviewScreen> createState() => _ShareReviewScreenState();
}

class _ShareReviewScreenState extends ConsumerState<ShareReviewScreen> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isIncome = false;
  bool _rejected = false;
  String? _selectedCategoryId;
  String? _selectedAccountId;
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = ref.read(categoryProvider).first.id;
    _selectedAccountId = ref.read(lastUsedAccountIdProvider);
    unawaited(_parseSharedItem());
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    unawaited(widget.item.cleanupTempFile());
    super.dispose();
  }

  Future<void> _parseSharedItem() async {
    String? rawText = widget.item.text;
    if ((rawText == null || rawText.isEmpty) && widget.item.hasImage) {
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final input = InputImage.fromFilePath(widget.item.imagePath!);
        final recognized = await recognizer.processImage(input);
        rawText = recognized.text;
      } catch (e, st) {
        reportNonFatal(e, st, 'share_review.ocr');
      } finally {
        await recognizer.close();
      }
    }

    if (!mounted) return;
    if (rawText == null || rawText.trim().isEmpty) {
      setState(() {
        _isLoading = false;
        _rejected = true;
      });
      return;
    }

    if (isRejectedNonTransactionMessage(rawText)) {
      setState(() {
        _isLoading = false;
        _rejected = true;
      });
      return;
    }

    final parsed = parseSharedTransaction(rawText);
    if (parsed == null) {
      setState(() {
        _isLoading = false;
        _rejected = true;
      });
      return;
    }

    final categories = ref.read(categoryProvider);
    var catId = _selectedCategoryId ?? categories.first.id;
    if (!parsed.isCredit && parsed.categoryHint != null) {
      final match = categories
          .where(
            (c) =>
                c.id == parsed.categoryHint ||
                c.name.toLowerCase().contains(parsed.categoryHint!),
          )
          .firstOrNull;
      if (match != null) catId = match.id;
    }

    setState(() {
      _isLoading = false;
      _isIncome = parsed.isCredit;
      _amountCtrl.text = parsed.amount.toInputString();
      _noteCtrl.text = parsed.note ?? '';
      _selectedCategoryId = catId;
    });
  }

  Future<void> _save() async {
    final userId = ref.read(currentSessionProvider)?.user.id;
    final amount = Money.tryParse(_amountCtrl.text);
    if (userId == null || amount == null || !amount.isPositive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid positive amount.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      AppHaptics.mediumImpact();
      final label = _noteCtrl.text.trim();
      if (_isIncome) {
        await ref.read(incomeRepositoryProvider).insert(
              Income(
                id: '',
                userId: userId,
                amount: amount,
                source: label.isEmpty ? 'Income' : label,
                accountId: _selectedAccountId,
                date: _selectedDate,
                createdAt: DateTime.now(),
              ),
            );
        ref.read(incomeDataVersionProvider.notifier).state++;
      } else {
        await ref.read(expenseRepositoryProvider).insert(
              Expense(
                id: '',
                userId: userId,
                categoryId: _selectedCategoryId ?? 'other',
                amount: amount,
                date: _selectedDate,
                note: label.isEmpty ? null : label,
                accountId: _selectedAccountId,
                createdAt: DateTime.now(),
              ),
            );
        ref.read(expenseDataVersionProvider.notifier).state++;
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(allExpensesProvider);
      }

      if (_selectedAccountId != null) {
        await ref
            .read(lastUsedAccountIdProvider.notifier)
            .setLastUsed(_selectedAccountId);
      }

      await widget.item.cleanupTempFile();
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'share_review.save');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save shared entry.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final categories = ref.watch(categoryProvider);
    final accounts = ref.watch(activeAccountsProvider);
    final parsedAmt = Money.tryParse(_amountCtrl.text);

    final dupExpense = (!_isIncome && parsedAmt != null && parsedAmt.isPositive)
        ? findLikelyDuplicateExpense(
            existing: ref.watch(allExpensesProvider).valueOrNull ?? const [],
            amount: parsedAmt,
            date: _selectedDate,
          )
        : null;
    final dupIncome = (_isIncome && parsedAmt != null && parsedAmt.isPositive)
        ? findLikelyDuplicateIncome(
            existing: ref.watch(allIncomesProvider).valueOrNull ?? const [],
            amount: parsedAmt,
            date: _selectedDate,
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Shared Item'),
        leading: IconButton(
          tooltip: 'Discard',
          icon: const Icon(Icons.close_rounded),
          onPressed: () async {
            await widget.item.cleanupTempFile();
            if (context.mounted) {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.home);
              }
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _rejected
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 48,
                          color: colors.outline,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Skipped non-transaction message',
                          style: AppTextStyles.titleMd(color: colors.onSurface),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'OTP codes, promotions, and unreadable screenshots are ignored automatically for your safety.',
                          style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton(
                          onPressed: () => context.go(AppRoutes.home),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    if (dupExpense != null || dupIncome != null)
                      Card(
                        color: colors.errorContainer.withValues(alpha: 0.2),
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: ListTile(
                          leading: Icon(
                            Icons.warning_amber_rounded,
                            color: colors.error,
                          ),
                          title: const Text('Possible duplicate'),
                          subtitle: Text(
                            'An entry for ${formatCurrency(parsedAmt!, currencyCode)} already exists around ${DateFormat('dd MMM').format(_selectedDate)}.',
                          ),
                        ),
                      ),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Expense')),
                        ButtonSegment(value: true, label: Text('Income')),
                      ],
                      selected: {_isIncome},
                      onSelectionChanged: (s) =>
                          setState(() => _isIncome = s.first),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _noteCtrl,
                      decoration: InputDecoration(
                        labelText: _isIncome ? 'Source' : 'Merchant / Note',
                      ),
                    ),
                    if (!_isIncome) ...[
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedCategoryId,
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: categories
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedCategoryId = v);
                        },
                      ),
                    ],
                    if (accounts.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String?>(
                        initialValue:
                            accounts.any((a) => a.id == _selectedAccountId)
                                ? _selectedAccountId
                                : null,
                        decoration: const InputDecoration(
                          labelText: 'Account (optional)',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Not specified'),
                          ),
                          ...accounts.map(
                            (a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _selectedAccountId = v),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(DateFormat('dd MMM yyyy').format(_selectedDate)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() => _selectedDate = picked);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton(
                      onPressed: _isSaving ? null : _save,
                      child: Text(
                        _isIncome ? 'Save Income' : 'Save Expense',
                      ),
                    ),
                  ],
                ),
    );
  }
}
