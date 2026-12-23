part of 'add_expense_screen.dart';

extension _AddExpenseSave on _AddExpenseScreenState {
  String? _validateAmount() {
    final text = _amountCtrl.text.trim().replaceAll(',', '');
    if (text.isEmpty) return 'Amount is required';
    final val = MathEvaluator.evaluateMoney(text);
    if (val == null) return 'Enter a valid amount or formula';
    if (!val.isPositive) return 'Amount must be greater than 0';
    return null;
  }

  bool _isDateValid() {
    final today = DateTime.now();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    return _selectedDate.isBefore(tomorrow);
  }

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

    _rebuild(() => _isSaving = true);

    try {
      final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
      if (userId == null) throw Exception('Not signed in');

      final evaluated = MathEvaluator.evaluateMoney(_amountCtrl.text);
      if (evaluated == null || !evaluated.isPositive) {
        _showSnack('Enter a valid amount', isError: true);
        _rebuild(() => _isSaving = false);
        return;
      }
      final amount = evaluated;
      final repo = ref.read(expenseRepositoryProvider);

      final customLabel = _customCategoryCtrl.text.trim();
      String effectiveCategoryId;
      if (_selectedCategoryId == 'other' && customLabel.isNotEmpty) {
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
        final categories = ref.read(categoryProvider);
        final found = categories
            .where((c) => c.name.toLowerCase() == customLabel.toLowerCase())
            .firstOrNull;
        effectiveCategoryId = found?.id ?? customLabel;
      } else {
        effectiveCategoryId = _selectedCategoryId;
      }

      final isSplitting =
          _splitData.isSplitEnabled && _splitData.participants.isNotEmpty;
      if (isSplitting && !_splitData.isValid) {
        _showSnack(
          'Friends total cannot exceed bill amount. Adjust split.',
          isError: true,
        );
        _rebuild(() => _isSaving = false);
        return;
      }

      final effectiveAmount = isSplitting ? _splitData.myShare : amount;

      final finalTags = List<Tag>.from(_selectedTags);
      if (isSplitting) {
        final allTags = ref.read(tagsProvider).valueOrNull ?? [];
        Tag? splitTag =
            allTags.where((t) => t.name.toLowerCase() == 'split').firstOrNull;
        if (splitTag == null) {
          try {
            splitTag = await ref.read(tagsProvider.notifier).addTag('split');
          } catch (e, st) {
            reportNonFatal(e, st, 'add_expense.auto_tag_split');
          }
        }
        if (splitTag != null &&
            !finalTags.any(
              (t) => t.id == splitTag!.id || t.name.toLowerCase() == 'split',
            )) {
          finalTags.add(splitTag);
        }
      }

      String? finalNote =
          _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      if (isSplitting) {
        final currency = ref.read(currencyProvider);
        final breakdown = _splitData.participants
            .where((p) => p.amount.isPositive)
            .map((p) =>
                '${p.personName} (${formatCurrency(p.amount, currency)})')
            .join(', ');
        final splitSummary =
            '[Split Bill: Total ${formatCurrency(amount, currency)} | Friends: $breakdown]';
        finalNote =
            finalNote != null ? '$finalNote\n$splitSummary' : splitSummary;
      }

      if (widget.existing != null) {
        await repo.update(
          widget.existing!.copyWith(
            categoryId: effectiveCategoryId,
            amount: effectiveAmount,
            date: _selectedDate,
            note: finalNote,
            accountId: _selectedAccountId,
            clearAccountId: _selectedAccountId == null,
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
            accountId: _selectedAccountId,
            createdAt: DateTime.now(),
            tags: finalTags,
          ),
        );
      }

      if (_selectedAccountId != null) {
        unawaited(
          ref
              .read(lastUsedAccountIdProvider.notifier)
              .setLastUsed(_selectedAccountId),
        );
      }

      if (isSplitting) {
        final ledgerRepo = ref.read(ledgerRepositoryProvider);
        final currency = ref.read(currencyProvider);
        final catName = ref
            .read(categoryProvider)
            .firstWhere(
              (c) => c.id == effectiveCategoryId,
              orElse: () => ref.read(categoryProvider).first,
            )
            .name;

        for (final p in _splitData.participants) {
          if (!p.amount.isPositive) continue;
          final ledgerEntry = LedgerEntry(
            id: '',
            userId: userId,
            personId: p.personId,
            amount: p.amount,
            direction: LedgerDirection.owedToMe,
            note:
                'Split: ${_noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : catName} (Total: ${formatCurrency(amount, currency)})',
            date: _selectedDate,
            createdAt: DateTime.now(),
          );
          await ledgerRepo.insertEntry(ledgerEntry);
        }
        ref.invalidate(ledgerPeopleProvider);
      }

      ref.read(expenseDataVersionProvider.notifier).state++;
      // ignore: unused_result
      ref.invalidate(monthlyExpensesProvider);
      // ignore: unused_result
      ref.invalidate(allExpensesProvider);
      final now = DateTime.now();
      ref.invalidate(insightTipFutureProvider(DateTime(now.year, now.month)));

      if (widget.existing == null) {
        unawaited(NotificationService().markLoggedToday());
      }

      if (mounted) {
        unawaited(refreshWidgetsFromRepo(ref));
      }

      if (!mounted) return;

      final checkAmount = isSplitting ? _splitData.myShare : amount;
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
            ? (isSplitting
                ? 'Expense updated & Ledger split saved!'
                : 'Expense updated!')
            : (isSplitting
                ? 'Expense & Ledger split saved!'
                : 'Expense saved!'),
        isError: false,
      );
      if (addAnother) {
        _rebuild(() {
          _amountCtrl.clear();
          _noteCtrl.clear();
          _splitData = ExpenseSplitData.initial(Money.zero);
          _isSaving = false;
        });
        AppHaptics.success();
        _showSnack('Expense saved! Ready for next entry.', isError: false);
        return;
      }

      await Future.delayed(const Duration(milliseconds: 600));
      NotificationService().calculateAndScheduleWeeklyDigest(ref);

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
        NotificationService().requestPermissionIfNeeded();
      }
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) _rebuild(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError
            ? context.appColors.errorContainer
            : context.appColors.secondaryContainer,
      ),
    );
  }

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
    if (picked != null) _rebuild(() => _selectedDate = picked);
  }
}
