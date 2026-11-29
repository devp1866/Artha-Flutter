import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/categories/app_categories.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/services/widget_sync_helper.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/receipt_ocr_service.dart';
import '../widgets/receipt_scan_sheet.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../tags/models/tag.dart';
import '../../tags/providers/tag_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../insights/providers/insight_provider.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/math_evaluator.dart';
import '../../../core/utils/transaction_text_parser.dart';
import '../widgets/fintech_keypad.dart';
import '../models/expense_split.dart';
import '../widgets/split_expense_section.dart';
import '../widgets/merchant_autocomplete_bar.dart';
import '../../ledger/models/ledger_entry.dart';
import '../../ledger/providers/ledger_provider.dart';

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
  final List<Tag> _selectedTags = [];
  bool _isSaving = false;
  bool _isScanningReceipt = false;
  bool _isAutoSuggested = false;
  ParsedTransactionAlert? _clipboardAlert;
  Timer? _debounce;
  ExpenseSplitData _splitData = ExpenseSplitData.initial(0.0);

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _amountCtrl.text = widget.existing!.amount.toStringAsFixed(2);
      _noteCtrl.text = widget.existing!.note ?? '';
      _selectedCategoryId = widget.existing!.categoryId;
      _selectedDate = widget.existing!.date;
      _selectedTags.addAll(widget.existing!.tags);
      // If editing a custom category, pre-fill the custom field
      if (ref.read(categoryProvider).every((c) => c.id != _selectedCategoryId)) {
        _customCategoryCtrl.text = _selectedCategoryId;
        _selectedCategoryId = 'other'; // show Other button selected
      }
    } else {
      _selectedCategoryId = ref.read(categoryProvider).first.id;
      _selectedDate = DateTime.now();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkClipboardForAlert();
      });
    }
    
    _noteCtrl.addListener(_onNoteChanged);
    _amountCtrl.addListener(_onAmountChanged);
  }

  Future<void> _checkClipboardForAlert() async {
    try {
      if (!await Clipboard.hasStrings()) return;
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text;
      if (raw == null || !mounted) return;
      final parsed = parseTransactionText(raw, requireAlertSignals: true);
      if (parsed != null && _amountCtrl.text.trim().isEmpty) {
        setState(() => _clipboardAlert = parsed);
      }
    } catch (_) {}
  }

  void _applyParsedAlert(ParsedTransactionAlert parsed) {
    AppHaptics.selectionClick();
    final amtStr = parsed.amount == parsed.amount.roundToDouble()
        ? parsed.amount.toInt().toString()
        : parsed.amount.toStringAsFixed(2);
    String matchedCategoryId = _selectedCategoryId;
    if (parsed.categoryHint != null) {
      final categories = ref.read(categoryProvider);
      final match = categories.where((c) {
        final name = c.name.toLowerCase();
        final id = c.id.toLowerCase();
        return id == parsed.categoryHint || name.contains(parsed.categoryHint!);
      }).firstOrNull;
      if (match != null) {
        matchedCategoryId = match.id;
      }
    }
    setState(() {
      _amountCtrl.text = amtStr;
      if (parsed.note != null && parsed.note!.isNotEmpty) {
        _noteCtrl.text = parsed.note!;
      }
      _selectedCategoryId = matchedCategoryId;
      _clipboardAlert = null;
    });
  }

  Future<void> _pasteAndParseFromNoteOrClipboard() async {
    AppHaptics.lightImpact();
    String? raw;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      raw = data?.text?.trim();
    } catch (_) {}

    ParsedTransactionAlert? parsed;
    if (raw != null && raw.isNotEmpty) {
      parsed = parseTransactionText(raw);
    }
    parsed ??= parseTransactionText(_noteCtrl.text);

    if (parsed != null) {
      _applyParsedAlert(parsed);
      if (mounted) {
        _showSnack('Extracted amount & details automatically.', isError: false);
      }
    } else if (mounted) {
      _showSnack(
        'Copy a bank/UPI SMS or type e.g. "450 lunch swiggy" to auto-fill.',
        isError: false,
      );
    }
  }

  Future<void> _scanReceipt() async {
    if (_isScanningReceipt || _isSaving) return;
    AppHaptics.mediumImpact();

    final ocrService = ReceiptOcrService();
    final isOnline = await ocrService.checkHasInternetAccess();
    if (!mounted) return;

    final source = await showReceiptSourceSheet(context, isOnline: isOnline);
    if (source == null || !mounted) return;

    setState(() => _isScanningReceipt = true);
    try {
      final parsed = await ocrService.scanFromSource(source);
      if (!mounted) return;
      setState(() => _isScanningReceipt = false);

      if (parsed == null) return;

      final review = await showReceiptScanReviewSheet(
        context,
        parsed: parsed,
        categories: ref.read(categoryProvider),
        currencyCode: ref.read(currencyProvider),
        fallbackCategoryId: _selectedCategoryId,
      );
      if (review == null || !mounted) return;

      final amtStr = review.amount == review.amount.roundToDouble()
          ? review.amount.toInt().toString()
          : review.amount.toStringAsFixed(2);
      setState(() {
        _amountCtrl.text = amtStr;
        if (review.note != null && review.note!.isNotEmpty) {
          _noteCtrl.text = review.note!;
        }
        _selectedDate = review.date;
        _selectedCategoryId = review.categoryId;
        _isAutoSuggested = false;
      });
      _showSnack('Receipt details applied. Verify and tap Save.', isError: false);
    } on ReceiptOcrException catch (e) {
      if (!mounted) return;
      setState(() => _isScanningReceipt = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) {
          final c = ctx.appColors;
          return AlertDialog(
            backgroundColor: c.surfaceContainerHigh,
            title: Row(
              children: [
                Icon(
                  e.mightNeedInternet
                      ? Icons.wifi_off_rounded
                      : Icons.document_scanner_outlined,
                  color: e.mightNeedInternet ? Colors.amber.shade700 : c.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    e.mightNeedInternet
                        ? 'Scanner Setup Required'
                        : 'Could Not Scan Receipt',
                    style: AppTextStyles.titleMd(color: c.onSurface),
                  ),
                ),
              ],
            ),
            content: Text(
              e.message,
              style: AppTextStyles.bodySm(color: c.onSurfaceVariant),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Enter Manually'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _scanReceipt();
                },
                child: const Text('Try Another Photo'),
              ),
            ],
          );
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isScanningReceipt = false);
      _showSnack('Could not scan receipt. Enter details manually.', isError: true);
    }
  }

  void _onAmountChanged() {
    if (!_splitData.isSplitEnabled) return;
    final evaluated = MathEvaluator.evaluate(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
    if (_splitData.isEquallySplit) {
      setState(() {
        _splitData = ExpenseSplitData.computeEqualSplit(
          isSplitEnabled: true,
          totalBill: evaluated,
          participants: _splitData.participants,
        );
      });
    } else {
      setState(() {
        _splitData = ExpenseSplitData.computeCustomSplit(
          isSplitEnabled: true,
          totalBill: evaluated,
          participants: _splitData.participants,
        );
      });
    }
  }

  void _onNoteChanged() {
    if (widget.existing != null) return; // Don't auto-suggest if editing
    
    final text = _noteCtrl.text.trim().toLowerCase();
    if (text.length < 5) {
      if (_isAutoSuggested) setState(() => _isAutoSuggested = false);
      return;
    }

    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _runAutoSuggest(text);
    });
  }

  void _runAutoSuggest(String currentNote) {
    final allExpenses = ref.read(allExpensesProvider).value ?? [];
    if (allExpenses.isEmpty) return;

    final Map<String, int> categoryCounts = {};
    int matchCount = 0;
    final currentWords = currentNote.split(RegExp(r'\W+')).where((w) => w.length >= 3).toSet();
    if (currentWords.isEmpty) return;

    for (final e in allExpenses) {
      final note = e.note?.toLowerCase() ?? '';
      final noteWords = note.split(RegExp(r'\W+')).where((w) => w.length >= 3).toSet();
      if (note.isNotEmpty && noteWords.intersection(currentWords).isNotEmpty) {
        categoryCounts[e.categoryId] = (categoryCounts[e.categoryId] ?? 0) + 1;
        matchCount++;
      }
    }

    if (matchCount > 0) {
      String? bestCategory;
      int maxCount = 0;
      categoryCounts.forEach((key, count) {
        if (count > maxCount) {
          maxCount = count;
          bestCategory = key;
        }
      });

      // If a clear majority (e.g. > 50% of matches) shares the same category
      if (bestCategory != null && (maxCount / matchCount) > 0.5) {
        if (_selectedCategoryId != bestCategory) {
          setState(() {
            _selectedCategoryId = bestCategory!;
            _isAutoSuggested = true;
          });
        }
      }
    }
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

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  String? _validateAmount() {
    final text = _amountCtrl.text.trim().replaceAll(',', '');
    if (text.isEmpty) return 'Amount is required';
    final val = MathEvaluator.evaluate(text);
    if (val == null) return 'Enter a valid amount or formula';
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

  Future<void> _save({bool addAnother = false}) async {
    AppHaptics.mediumImpact();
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

      final evaluated = MathEvaluator.evaluate(_amountCtrl.text.trim().replaceAll(',', ''));
      if (evaluated == null || evaluated <= 0) {
        _showSnack('Enter a valid amount', isError: true);
        setState(() => _isSaving = false);
        return;
      }
      final amount = evaluated;
      final repo = ref.read(expenseRepositoryProvider);

      // Resolve category: if "Other" with custom text, upsert a real DB category first
      final customLabel = _customCategoryCtrl.text.trim();
      String effectiveCategoryId;
      if (_selectedCategoryId == 'other' && customLabel.isNotEmpty) {
        // Create/find the custom category in the DB and use its real UUID
        final catNotifier = ref.read(categoryProvider.notifier);
        try {
          await catNotifier.createCustomCategory(
            customLabel,
            Icons.category_rounded,
            const Color(0xFF918FA1),
          );
        } catch (_) {
          // Already exists — that's fine, we just need the ID
        }
        // Find the newly created/existing category UUID
        final categories = ref.read(categoryProvider);
        final found = categories.where((c) => c.name.toLowerCase() == customLabel.toLowerCase()).firstOrNull;
        effectiveCategoryId = found?.id ?? customLabel; // fallback to label only if not found
      } else {
        effectiveCategoryId = _selectedCategoryId;
      }

      final isSplitting = _splitData.isSplitEnabled && _splitData.participants.isNotEmpty;
      if (isSplitting && !_splitData.isValid) {
        _showSnack('Friends total cannot exceed bill amount. Adjust split.', isError: true);
        setState(() => _isSaving = false);
        return;
      }

      final effectiveAmount = isSplitting ? _splitData.myShare : amount;

      // Auto-tag with #split if splitting with friends
      final finalTags = List<Tag>.from(_selectedTags);
      if (isSplitting) {
        final allTags = ref.read(tagsProvider).valueOrNull ?? [];
        Tag? splitTag = allTags.where((t) => t.name.toLowerCase() == 'split').firstOrNull;
        if (splitTag == null) {
          try {
            splitTag = await ref.read(tagsProvider.notifier).addTag('split');
          } catch (_) {}
        }
        if (splitTag != null && !finalTags.any((t) => t.id == splitTag!.id || t.name.toLowerCase() == 'split')) {
          finalTags.add(splitTag);
        }
      }

      // Auto-append split summary note
      String? finalNote = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      if (isSplitting) {
        final currency = ref.read(currencyProvider);
        final breakdown = _splitData.participants
            .where((p) => p.amount > 0)
            .map((p) => '${p.personName} (${formatCurrency(p.amount, currency)})')
            .join(', ');
        final splitSummary = '[Split Bill: Total ${formatCurrency(amount, currency)} | Friends: $breakdown]';
        finalNote = finalNote != null ? '$finalNote\n$splitSummary' : splitSummary;
      }

      if (widget.existing != null) {
        await repo.update(
          widget.existing!.copyWith(
            categoryId: effectiveCategoryId,
            amount: effectiveAmount,
            date: _selectedDate,
            note: finalNote,
            tags: finalTags,
          ),
        );
      } else {
        await repo.insert(
          Expense(
            id: '',
            userId: userId,
            categoryId: effectiveCategoryId,
            amount: effectiveAmount,
            date: _selectedDate,
            note: finalNote,
            createdAt: DateTime.now(),
            tags: finalTags,
          ),
        );
      }

      if (isSplitting) {
        final ledgerRepo = ref.read(ledgerRepositoryProvider);
        final currency = ref.read(currencyProvider);
        final catName = ref.read(categoryProvider)
            .firstWhere((c) => c.id == effectiveCategoryId, orElse: () => ref.read(categoryProvider).first)
            .name;

        for (final p in _splitData.participants) {
          if (p.amount <= 0) continue;
          final ledgerEntry = LedgerEntry(
            id: '',
            userId: userId,
            personId: p.personId,
            amount: p.amount,
            direction: LedgerDirection.owedToMe,
            note: 'Split: ${_noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : catName} (Total: ${formatCurrency(amount, currency)})',
            date: _selectedDate,
            createdAt: DateTime.now(),
          );
          await ledgerRepo.insertEntry(ledgerEntry);
        }
        ref.invalidate(ledgerPeopleProvider);
      }

      // Invalidate so Home, Analytics & History refresh immediately
      ref.read(expenseDataVersionProvider.notifier).state++;
      // ignore: unused_result
      ref.invalidate(monthlyExpensesProvider);
      // ignore: unused_result
      ref.invalidate(allExpensesProvider);
      // Invalidate insight cache so insights reflect new data on next open
      final now = DateTime.now();
      ref.invalidate(insightTipFutureProvider(DateTime(now.year, now.month)));

      // Mark today as logged so the daily reminder is skipped
      if (widget.existing == null) {
        unawaited(NotificationService().markLoggedToday());
      }

      // Update all home screen widgets using authoritative current-month data
      if (mounted) {
        unawaited(refreshWidgetsFromRepo(ref));
      }

      if (!mounted) return;
      
      final checkAmount = isSplitting ? _splitData.myShare : amount;

      // We call the central notification service to check and alert.
      // We do it asynchronously without awaiting so the UI isn't blocked.
      NotificationService().checkBudgets(
        ref: ref,
        amount: checkAmount,
        categoryId: effectiveCategoryId,
        date: _selectedDate,
        existingAmount: widget.existing?.amount,
      );

      AppHaptics.lightImpact();

      _showSnack(
        widget.existing != null
            ? (isSplitting ? 'Expense updated & Ledger split saved!' : 'Expense updated!')
            : (isSplitting ? 'Expense & Ledger split saved!' : 'Expense saved!'),
        isError: false,
      );
      if (addAnother) {
        setState(() {
          _amountCtrl.clear();
          _noteCtrl.clear();
          _splitData = ExpenseSplitData.initial(0.0);
          _isSaving = false;
        });
        AppHaptics.success();
        _showSnack('Expense saved! Ready for next entry.', isError: false);
        return;
      }

      await Future.delayed(const Duration(milliseconds: 600));
      // Trigger Weekly Digest recalculation since expenses changed
      NotificationService().calculateAndScheduleWeeklyDigest(ref);

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
        
        // Request notification permission if needed (non-blocking)
        NotificationService().requestPermissionIfNeeded();
      }
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? context.appColors.errorContainer : context.appColors.secondaryContainer,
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
                primary: context.appColors.primaryContainer,
                onPrimary: context.appColors.onPrimaryContainer,
                surface: context.appColors.surfaceContainerHigh,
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
                  if (!isEditing && _clipboardAlert != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _ClipboardAlertPill(
                      alert: _clipboardAlert!,
                      currencyCode: ref.watch(currencyProvider),
                      onApply: () => _applyParsedAlert(_clipboardAlert!),
                      onDismiss: () => setState(() => _clipboardAlert = null),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.stackGap),

                  // ── Category grid ────────────────────────────────────
                  _CategoryGrid(
                    selected: _selectedCategoryId,
                    isAutoSuggested: _isAutoSuggested,
                    onSelect: (id) {
                      setState(() {
                        _selectedCategoryId = id;
                        _isAutoSuggested = false; // clear badge on manual select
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
                                color: context.appColors.surfaceContainer,
                                borderRadius: AppRadius.lgAll,
                                border: Border.all(
                                  color: context.appColors.primaryContainer.withValues(alpha: 0.50),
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
                                      style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                                      decoration: InputDecoration(
                                        hintText: 'e.g. Gym, Rent, Petrol…',
                                        hintStyle: AppTextStyles.bodySm(
                                          color: context.appColors.onSurfaceVariant.withValues(alpha: 0.60),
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

                  // ── Smart Merchant Auto-Complete Strip ─────────────
                  if (!isEditing)
                    MerchantAutocompleteBar(
                      query: _noteCtrl.text,
                      onSelected: (merchant) {
                        setState(() {
                          _noteCtrl.text = merchant.name;
                          _selectedCategoryId = merchant.categoryId;
                          for (final t in merchant.tags) {
                            if (!_selectedTags.any((existing) => existing.id == t.id)) {
                              _selectedTags.add(t);
                            }
                          }
                        });
                      },
                    ),

                  // ── Note ─────────────────────────────────────────────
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
                            style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                            decoration: InputDecoration(
                              hintText: 'Note, merchant, or "450 dinner"',
                              hintStyle: AppTextStyles.bodySm(
                                color: context.appColors.onSurfaceVariant.withValues(alpha: 0.50),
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

                  // ── Tags ─────────────────────────────────────────────
                  _TagsSection(
                    selectedTags: _selectedTags,
                    onTagsChanged: (tags) => setState(() {
                      _selectedTags.clear();
                      _selectedTags.addAll(tags);
                    }),
                  ),

                  // ── Split with Friends (Ledger Bridge) ─────────────
                  const SizedBox(height: AppSpacing.stackGap),
                  SplitExpenseSection(
                    totalBill: MathEvaluator.evaluate(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0,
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

      // ── Save button pinned to bottom ──────────────────────────────────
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
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                      side: BorderSide(
                        color: context.appColors.primaryContainer.withValues(alpha: 0.6),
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
                    boxShadow: AppTheme.indigoGlowShadow,
                  ),
                  child: FilledButton(
                    onPressed: _isSaving ? null : () => _save(addAnother: false),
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
                            style: AppTextStyles.titleMd(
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

// =============================================================================
// Tags section
// =============================================================================

class _TagsSection extends ConsumerStatefulWidget {
  final List<Tag> selectedTags;
  final ValueChanged<List<Tag>> onTagsChanged;

  const _TagsSection({required this.selectedTags, required this.onTagsChanged});

  @override
  ConsumerState<_TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends ConsumerState<_TagsSection> {
  final _newTagCtrl = TextEditingController();

  @override
  void dispose() {
    _newTagCtrl.dispose();
    super.dispose();
  }

  void _addTag(Tag tag) {
    AppHaptics.lightImpact();
    if (!widget.selectedTags.contains(tag)) {
      widget.onTagsChanged([...widget.selectedTags, tag]);
    }
  }

  void _removeTag(Tag tag) {
    AppHaptics.lightImpact();
    widget.onTagsChanged(widget.selectedTags.where((t) => t.id != tag.id).toList());
  }

  Future<void> _createNewTag() async {
    final text = _newTagCtrl.text.trim();
    if (text.isEmpty) return;
    
    _newTagCtrl.clear();
    final newTag = await ref.read(tagsProvider.notifier).addTag(text);
    _addTag(newTag);
  }

  Future<void> _confirmDeleteTag(Tag tag) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text('Delete Tag?', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
        content: Text('Are you sure you want to permanently delete the "${tag.name}" tag? It will be removed from all history.', style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: AppTextStyles.labelCaps(color: context.appColors.primary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.appColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete', style: AppTextStyles.labelCaps(color: context.appColors.onError)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      await ref.read(tagsProvider.notifier).deleteTag(tag.id);
      if (widget.selectedTags.contains(tag)) {
        _removeTag(tag);
      }
      // Force history to refresh so tags vanish from UI
      ref.read(expenseDataVersionProvider.notifier).state++;
      ref.invalidate(monthlyExpensesProvider);
      ref.invalidate(allExpensesProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allTagsAsync = ref.watch(tagsProvider);
    
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tags', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          const SizedBox(height: AppSpacing.sm),
          
          // Existing tags
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: widget.selectedTags.map((tag) {
              return Chip(
                label: Text(tag.name),
                onDeleted: () => _removeTag(tag),
                backgroundColor: context.appColors.primaryContainer.withValues(alpha: 0.3),
                deleteIconColor: context.appColors.primary,
                labelStyle: AppTextStyles.labelCaps(color: context.appColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.pill,
                  side: BorderSide(color: context.appColors.primaryContainer),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
          
          // Available tags or create new
          allTagsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (allTags) {
              final unselectedTags = allTags.where((t) => !widget.selectedTags.contains(t)).toList();
              
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (allTags.isEmpty && widget.selectedTags.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        'No tags yet. Add tags to categorize your expenses further.',
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                      ),
                    ),
                  if (unselectedTags.isNotEmpty) ...[
                    Text('Long-press a tag to delete it permanently', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant.withValues(alpha: 0.6))),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: unselectedTags.map((tag) {
                        return GestureDetector(
                          onLongPress: () => _confirmDeleteTag(tag),
                          child: ActionChip(
                            label: Text(tag.name),
                            onPressed: () => _addTag(tag),
                            backgroundColor: context.appColors.surfaceContainerLowest,
                            labelStyle: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.pill,
                              side: BorderSide(color: context.appColors.outlineVariant),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newTagCtrl,
                          style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                          decoration: InputDecoration(
                            hintText: 'Add new tag...',
                            hintStyle: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant.withValues(alpha: 0.5)),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                            border: OutlineInputBorder(borderRadius: AppRadius.pill, borderSide: BorderSide(color: context.appColors.outlineVariant)),
                            enabledBorder: OutlineInputBorder(borderRadius: AppRadius.pill, borderSide: BorderSide(color: context.appColors.outlineVariant)),
                          ),
                          onSubmitted: (_) => _createNewTag(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton(
                        tooltip: 'Add tag',
                        icon: Icon(Icons.add_rounded, color: context.appColors.primary),
                        onPressed: _createNewTag,
                        style: IconButton.styleFrom(
                          backgroundColor: context.appColors.primaryContainer,
                        ),
                      )
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Amount section — big centered input + date pill
// =============================================================================

class _AmountSection extends ConsumerWidget {
  final TextEditingController controller;
  final DateTime selectedDate;
  final VoidCallback onDateTap;

  const _AmountSection({
    required this.controller,
    required this.selectedDate,
    required this.onDateTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(currencyProvider);
    final currencySymbol = getCurrencySymbol(currencyCode);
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
              currencySymbol,
              style: AppTextStyles.headlineLg(color: context.appColors.onSurfaceVariant),
            ),
            const SizedBox(width: 4),
            IntrinsicWidth(
              child: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.,+\-*/×÷ ]')),
                ],
                style: AppTextStyles.dataMonoHero(color: context.appColors.onSurface),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: '0.00',
                  hintStyle: AppTextStyles.dataMonoHero(
                    color: context.appColors.outlineVariant,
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

        // Live math evaluation preview pill (e.g. 150 + 45 -> = ₹195.00)
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final text = value.text.trim();
            final containsOp = text.contains(RegExp(r'[+\-*/×÷]'));
            if (!containsOp) return const SizedBox(height: AppSpacing.xs);
            final result = MathEvaluator.evaluate(text);
            if (result == null) return const SizedBox(height: AppSpacing.xs);

            return Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: GestureDetector(
                onTap: () {
                  AppHaptics.lightImpact();
                  controller.text = result == result.roundToDouble()
                      ? result.toInt().toString()
                      : result.toStringAsFixed(2);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.appColors.primaryContainer.withValues(alpha: 0.15),
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: context.appColors.primaryContainer.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.functions_rounded, size: 14, color: context.appColors.primaryContainer),
                      const SizedBox(width: 4),
                      Text(
                        '= ${formatCurrency(result, currencyCode)}',
                        style: AppTextStyles.dataMono(color: context.appColors.primaryContainer),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '(tap to apply)',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.onSurfaceVariant.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),

        const SizedBox(height: AppSpacing.xs),

        // Action buttons: Date picker and Calculator modal
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: () {
                AppHaptics.lightImpact();
                onDateTap();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerHigh,
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: context.appColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      isToday ? 'Today, ${DateFormat('MMM d').format(selectedDate)}' : dateLabel,
                      style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: context.appColors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            GestureDetector(
              onTap: () {
                AppHaptics.lightImpact();
                FintechCalculatorSheet.show(
                  context: context,
                  initialValue: controller.text,
                  currencyCode: currencyCode,
                  onApply: (val) {
                    controller.text = val == val.roundToDouble()
                        ? val.toInt().toString()
                        : val.toStringAsFixed(2);
                  },
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerHigh,
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calculate_rounded,
                      size: 16,
                      color: context.appColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'Calculator',
                      style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // Quick amount adjustment pills (+10, +50, +100, +500)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm + 2),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [10, 50, 100, 500].map((amt) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () {
                      AppHaptics.selectionClick();
                      final current = double.tryParse(
                              controller.text.trim().replaceAll(',', '')) ??
                          0;
                      final total = current + amt;
                      controller.text = total == total.roundToDouble()
                          ? total.toInt().toString()
                          : total.toStringAsFixed(2);
                    },
                    borderRadius: AppRadius.pill,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: context.appColors.surfaceContainerHigh,
                        borderRadius: AppRadius.pill,
                        border:
                            Border.all(color: context.appColors.cardBorder),
                      ),
                      child: Text(
                        '+$amt',
                        style: AppTextStyles.labelCaps(
                          color: context.appColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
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

class _CategoryGrid extends ConsumerWidget {
  final String selected;
  final bool isAutoSuggested;
  final ValueChanged<String> onSelect;

  const _CategoryGrid({
    required this.selected,
    required this.onSelect,
    this.isAutoSuggested = false,
  });

  List<AppCategory> _sortCategoriesContextually(List<AppCategory> list) {
    final hour = DateTime.now().hour;
    final List<String> priorityOrder;
    if (hour >= 5 && hour < 12) {
      // Morning (5 AM - 12 PM): Food, Groceries, Transport, Bills
      priorityOrder = ['food', 'groceries', 'transport', 'bills', 'health', 'shopping', 'entertainment', 'other'];
    } else if (hour >= 12 && hour < 17) {
      // Afternoon (12 PM - 5 PM): Food, Groceries, Shopping, Bills
      priorityOrder = ['food', 'groceries', 'shopping', 'bills', 'transport', 'entertainment', 'health', 'other'];
    } else {
      // Evening / Night (5 PM - 5 AM): Food, Entertainment, Shopping, Transport
      priorityOrder = ['food', 'entertainment', 'shopping', 'transport', 'groceries', 'health', 'bills', 'other'];
    }

    final sorted = List<AppCategory>.from(list);
    sorted.sort((a, b) {
      final indexA = priorityOrder.indexOf(a.id);
      final indexB = priorityOrder.indexOf(b.id);
      final rankA = indexA == -1 ? 99 : indexA;
      final rankB = indexB == -1 ? 99 : indexB;
      return rankA.compareTo(rankB);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawCategories = ref.watch(categoryProvider);
    final categories = _sortCategoriesContextually(rawCategories);
    
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CATEGORY',
                style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
              ),
              if (isAutoSuggested)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.appColors.primaryContainer.withValues(alpha: 0.3),
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 14, color: context.appColors.primary),
                      const SizedBox(width: 4),
                      Text('Auto-suggested', style: AppTextStyles.labelCaps(color: context.appColors.primary).copyWith(fontSize: 10)),
                    ],
                  ),
                ),
            ],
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
            itemCount: categories.length,
            itemBuilder: (context, i) {
              final cat = categories[i];
              final isSelected = cat.id == selected;
              return _CategoryButton(
                cat: cat,
                isSelected: isSelected,
                onTap: () {
                  AppHaptics.lightImpact();
                  onSelect(cat.id);
                },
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
          color: isSelected ? context.appColors.primaryContainer : Colors.transparent,
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: isSelected
                ? context.appColors.primaryContainer
                : context.appColors.outlineVariant.withValues(alpha: 0.30),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: cat.color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    spreadRadius: 1,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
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
                    ? context.appColors.onPrimaryContainer.withValues(alpha: 0.15)
                    : context.appColors.surfaceContainerHigh,
              ),
              child: Icon(
                cat.icon,
                size: 22,
                color: isSelected ? context.appColors.onPrimaryContainer : cat.color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              cat.name,
              style: AppTextStyles.labelCaps(
                color: isSelected
                    ? context.appColors.onPrimaryContainer
                    : context.appColors.onSurfaceVariant,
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

class _ClipboardAlertPill extends StatelessWidget {
  final ParsedTransactionAlert alert;
  final String currencyCode;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  const _ClipboardAlertPill({
    required this.alert,
    required this.currencyCode,
    required this.onApply,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final amountText = formatCurrency(alert.amount, currencyCode);
    final subtitle = (alert.note != null && alert.note!.isNotEmpty)
        ? '$amountText • ${alert.note}'
        : amountText;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: c.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: c.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              alert.isBankAlert
                  ? Icons.account_balance_wallet_rounded
                  : Icons.content_paste_go_rounded,
              size: 16,
              color: c.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  alert.isBankAlert
                      ? 'Detected payment alert'
                      : 'Detected expense snippet',
                  style: AppTextStyles.labelCaps(color: c.primary),
                ),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySm(color: c.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          TextButton(
            onPressed: onApply,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Apply'),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: c.onSurfaceVariant,
            ),
            tooltip: 'Dismiss',
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}
