import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/receipt_ocr_service.dart';
import '../../../core/services/widget_sync_helper.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/press_scale.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/math_evaluator.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/transaction_text_parser.dart';
import '../../accounts/providers/account_provider.dart';
import '../../accounts/widgets/account_picker_field.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../insights/providers/insight_provider.dart';
import '../../ledger/models/ledger_entry.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../tags/models/tag.dart';
import '../../tags/providers/tag_provider.dart';
import '../models/expense_split.dart';
import '../widgets/fintech_keypad.dart';
import '../widgets/merchant_autocomplete_bar.dart';
import '../widgets/receipt_scan_sheet.dart';
import '../widgets/split_expense_section.dart';

part 'add_expense_actions.dart';
part 'add_expense_save.dart';
part 'add_expense_tags_section.dart';
part 'add_expense_amount_section.dart';
part 'add_expense_widgets.dart';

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
  String? _selectedAccountId;
  final List<Tag> _selectedTags = [];
  bool _isSaving = false;
  bool _isScanningReceipt = false;
  bool _isAutoSuggested = false;
  ParsedTransactionAlert? _clipboardAlert;
  Timer? _debounce;
  ExpenseSplitData _splitData = ExpenseSplitData.initial(Money.zero);

  void _rebuild(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _amountCtrl.text = widget.existing!.amount.toDecimalString();
      _noteCtrl.text = widget.existing!.note ?? '';
      _selectedCategoryId = widget.existing!.categoryId;
      _selectedDate = widget.existing!.date;
      _selectedAccountId = widget.existing!.accountId;
      _selectedTags.addAll(widget.existing!.tags);
      if (ref.read(categoryProvider).every((c) => c.id != _selectedCategoryId)) {
        _customCategoryCtrl.text = _selectedCategoryId;
        _selectedCategoryId = 'other';
      }
    } else {
      _selectedCategoryId = ref.read(categoryProvider).first.id;
      _selectedDate = DateTime.now();
      _selectedAccountId = ref.read(lastUsedAccountIdProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkClipboardForAlert();
      });
    }

    _noteCtrl.addListener(_onNoteChanged);
    _amountCtrl.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _noteCtrl.removeListener(_onNoteChanged);
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _customCategoryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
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
        actions: [
          if (_isScanningReceipt)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Scan Receipt (On-Device)',
              icon: const Icon(Icons.document_scanner_rounded),
              onPressed: _scanReceipt,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                120,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AmountSection(
                    controller: _amountCtrl,
                    selectedDate: _selectedDate,
                    onDateTap: _pickDate,
                  ),
                  AnimatedSize(
                    duration: AppMotion.of(context, AppMotion.medium),
                    curve: AppMotion.curveOf(context, AppMotion.emphasized),
                    child: (!isEditing && _clipboardAlert != null)
                        ? Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.sm),
                            child: _ClipboardAlertPill(
                              alert: _clipboardAlert!,
                              currencyCode: ref.watch(currencyProvider),
                              onApply: () => _applyParsedAlert(_clipboardAlert!),
                              onDismiss: () =>
                                  setState(() => _clipboardAlert = null),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(height: AppSpacing.stackGap),
                  _CategoryGrid(
                    selected: _selectedCategoryId,
                    isAutoSuggested: _isAutoSuggested,
                    onSelect: (id) {
                      setState(() {
                        _selectedCategoryId = id;
                        _isAutoSuggested = false;
                        if (id != 'other') _customCategoryCtrl.clear();
                      });
                    },
                  ),
                  AnimatedSize(
                    duration: AppMotion.of(context, AppMotion.medium),
                    curve: AppMotion.curveOf(context, AppMotion.emphasized),
                    child: _selectedCategoryId == 'other'
                        ? Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.md),
                            child: Container(
                              decoration: BoxDecoration(
                                color: context.appColors.surfaceContainer,
                                borderRadius: AppRadius.lgAll,
                                border: Border.all(
                                  color: context.appColors.primaryContainer
                                      .withValues(alpha: 0.50),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.edit_rounded,
                                    size: 18,
                                    color: context.appColors.primary,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: TextField(
                                      controller: _customCategoryCtrl,
                                      autofocus: true,
                                      style: AppTextStyles.bodyLg(
                                        color: context.appColors.onSurface,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'e.g. Gym, Rent, Petrol…',
                                        hintStyle: AppTextStyles.bodySm(
                                          color: context
                                              .appColors.onSurfaceVariant
                                              .withValues(alpha: 0.60),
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
                  if (!isEditing)
                    MerchantAutocompleteBar(
                      query: _noteCtrl.text,
                      onSelected: (merchant) {
                        setState(() {
                          _noteCtrl.text = merchant.name;
                          _selectedCategoryId = merchant.categoryId;
                          for (final t in merchant.tags) {
                            if (!_selectedTags
                                .any((existing) => existing.id == t.id)) {
                              _selectedTags.add(t);
                            }
                          }
                        });
                      },
                    ),
                  Container(
                    decoration: BoxDecoration(
                      color: context.appColors.surfaceContainer,
                      borderRadius: AppRadius.lgAll,
                      border: Border.all(color: context.appColors.cardBorder),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Icon(
                            Icons.notes_rounded,
                            color: context.appColors.onSurfaceVariant,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _noteCtrl,
                            maxLines: 2,
                            style: AppTextStyles.bodySm(
                              color: context.appColors.onSurface,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Note, merchant, or "450 dinner"',
                              hintStyle: AppTextStyles.bodySm(
                                color: context.appColors.onSurfaceVariant
                                    .withValues(alpha: 0.50),
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Scan receipt photo',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.document_scanner_outlined,
                            size: 20,
                            color: context.appColors.secondary,
                          ),
                          onPressed: _isScanningReceipt ? null : _scanReceipt,
                        ),
                        if (!isEditing)
                          IconButton(
                            tooltip: 'Paste bank alert or parse note',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.content_paste_go_rounded,
                              size: 20,
                              color: context.appColors.primary,
                            ),
                            onPressed: _pasteAndParseFromNoteOrClipboard,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.stackGap),
                  Consumer(
                    builder: (context, ref, _) {
                      final accountsAsync = ref.watch(accountsProvider);
                      final active = ref.watch(activeAccountsProvider);
                      final all = accountsAsync.valueOrNull ?? const [];
                      final archivedSelected = _selectedAccountId != null &&
                              !active.any((a) => a.id == _selectedAccountId)
                          ? all
                              .where((a) => a.id == _selectedAccountId)
                              .firstOrNull
                          : null;
                      final displayAccounts = [
                        ...active,
                        if (archivedSelected != null) archivedSelected,
                      ];
                      return Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppSpacing.stackGap),
                        child: AccountPickerField(
                          accounts: displayAccounts,
                          selectedAccountId: _selectedAccountId,
                          label: 'Paid via (optional)',
                          emptyLabel: 'Not specified',
                          isLoading: accountsAsync.isLoading,
                          onManageAccounts: () async {
                            await context.push(AppRoutes.accounts);
                            if (mounted) {
                              ref.invalidate(accountsProvider);
                            }
                          },
                          onChanged: (v) {
                            setState(() => _selectedAccountId = v);
                          },
                        ),
                      );
                    },
                  ),
                  _TagsSection(
                    selectedTags: _selectedTags,
                    onTagsChanged: (tags) => setState(() {
                      _selectedTags.clear();
                      _selectedTags.addAll(tags);
                    }),
                  ),
                  const SizedBox(height: AppSpacing.stackGap),
                  SplitExpenseSection(
                    totalBill:
                        MathEvaluator.evaluateMoney(_amountCtrl.text) ??
                            Money.zero,
                    splitData: _splitData,
                    onSplitChanged: (splitData) {
                      setState(() => _splitData = splitData);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              if (!isEditing) ...[
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : () => _save(addAnother: true),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape:
                          RoundedRectangleBorder(borderRadius: AppRadius.pill),
                      side: BorderSide(
                        color: context.appColors.primaryContainer
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      'Save & Next',
                      style: AppTextStyles.labelLg(
                        color: context.appColors.primaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                flex: 3,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.buttonLarge,
                    boxShadow: AppTheme.indigoGlowFor(context.appColors),
                  ),
                  child: FilledButton(
                    onPressed:
                        _isSaving ? null : () => _save(addAnother: false),
                    child: _isSaving
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.appColors.onPrimaryContainer,
                            ),
                          )
                        : Text(
                            isEditing ? 'Update Expense' : 'Save Expense',
                            style: AppTextStyles.labelLg(
                              color: context.appColors.onPrimaryContainer,
                            ),
                          ),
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
