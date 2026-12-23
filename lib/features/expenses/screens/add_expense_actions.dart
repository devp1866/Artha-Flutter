part of 'add_expense_screen.dart';

extension _AddExpenseActions on _AddExpenseScreenState {
  Future<void> _checkClipboardForAlert() async {
    try {
      if (!await Clipboard.hasStrings()) return;
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text;
      if (raw == null || !mounted) return;
      final parsed = parseTransactionText(raw, requireAlertSignals: true);
      if (parsed != null && _amountCtrl.text.trim().isEmpty) {
        _rebuild(() => _clipboardAlert = parsed);
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'add_expense.clipboard_check');
    }
  }

  void _applyParsedAlert(ParsedTransactionAlert parsed) {
    AppHaptics.selectionClick();
    final amtStr = parsed.amount.toInputString();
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
    _rebuild(() {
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
    } catch (e, st) {
      reportNonFatal(e, st, 'add_expense.clipboard_paste');
    }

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

    _rebuild(() => _isScanningReceipt = true);
    try {
      final parsed = await ocrService.scanFromSource(source);
      if (!mounted) return;
      _rebuild(() => _isScanningReceipt = false);

      if (parsed == null) return;

      final review = await showReceiptScanReviewSheet(
        context,
        parsed: parsed,
        categories: ref.read(categoryProvider),
        currencyCode: ref.read(currencyProvider),
        fallbackCategoryId: _selectedCategoryId,
      );
      if (review == null || !mounted) return;

      final amtStr = review.amount.toInputString();
      _rebuild(() {
        _amountCtrl.text = amtStr;
        if (review.note != null && review.note!.isNotEmpty) {
          _noteCtrl.text = review.note!;
        }
        _selectedDate = review.date;
        _selectedCategoryId = review.categoryId;
        _isAutoSuggested = false;
      });
      _showSnack(
        'Receipt details applied. Verify and tap Save.',
        isError: false,
      );
    } on ReceiptOcrException catch (e) {
      if (!mounted) return;
      _rebuild(() => _isScanningReceipt = false);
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
      _rebuild(() => _isScanningReceipt = false);
      _showSnack(
        'Could not scan receipt. Enter details manually.',
        isError: true,
      );
    }
  }

  void _onAmountChanged() {
    if (!_splitData.isSplitEnabled) return;
    final evaluated = MathEvaluator.evaluateMoney(_amountCtrl.text) ?? Money.zero;
    if (_splitData.isEquallySplit) {
      _rebuild(() {
        _splitData = ExpenseSplitData.computeEqualSplit(
          isSplitEnabled: true,
          totalBill: evaluated,
          participants: _splitData.participants,
        );
      });
    } else {
      _rebuild(() {
        _splitData = ExpenseSplitData.computeCustomSplit(
          isSplitEnabled: true,
          totalBill: evaluated,
          participants: _splitData.participants,
        );
      });
    }
  }

  void _onNoteChanged() {
    if (widget.existing != null) return;

    final text = _noteCtrl.text.trim().toLowerCase();
    if (text.length < 5) {
      if (_isAutoSuggested) _rebuild(() => _isAutoSuggested = false);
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
    final currentWords = currentNote
        .split(RegExp(r'\W+'))
        .where((w) => w.length >= 3)
        .toSet();
    if (currentWords.isEmpty) return;

    for (final e in allExpenses) {
      final note = e.note?.toLowerCase() ?? '';
      final noteWords =
          note.split(RegExp(r'\W+')).where((w) => w.length >= 3).toSet();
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

      if (bestCategory != null && (maxCount / matchCount) > 0.5) {
        if (_selectedCategoryId != bestCategory) {
          _rebuild(() {
            _selectedCategoryId = bestCategory!;
            _isAutoSuggested = true;
          });
        }
      }
    }
  }
}
