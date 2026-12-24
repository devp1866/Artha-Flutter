part of 'person_detail_screen.dart';

extension _PersonDetailPaymentAndDialogs on _PersonDetailScreenState {
  Future<void> _showEditNameDialog(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(text: widget.personName);
    final formKey = GlobalKey<FormState>();
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: const Text('Edit Name'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (val) =>
                (val == null || val.trim().isEmpty) ? 'Required' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, ctrl.text.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName != widget.personName && mounted) {
      try {
        final balance = ref
            .read(ledgerPeopleProvider)
            .value
            ?.firstWhere((p) => p.person.id == widget.personId);
        if (balance != null) {
          final updated = balance.person.copyWith(name: newName);
          await ref.read(ledgerRepositoryProvider).updatePerson(updated);
          ref.invalidate(ledgerPeopleProvider);
          AppHaptics.lightImpact();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to update name: $e')),
          );
        }
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final colors = context.appColors;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surfaceContainerHigh,
        title: const Text('Delete Person'),
        content: Text(
          'Are you sure you want to delete ${widget.personName}? All their history will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: colors.error)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      if (!context.mounted) return;
      try {
        await ref.read(ledgerRepositoryProvider).deletePerson(widget.personId);
        ref.invalidate(ledgerPeopleProvider);
        AppHaptics.mediumImpact();
        if (context.mounted) {
          context.pop();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete: $e')),
          );
        }
      }
    }
  }

  Future<void> _showRecordPaymentSheet(
    List<LedgerEntry> active,
    Money net,
  ) async {
    AppHaptics.lightImpact();
    final colors = context.appColors;
    final currencyCode = ref.read(currencyProvider);
    final absNet = net.abs();
    final ctrl = TextEditingController(text: absNet.toDecimalString());
    String paymentMode = 'UPI';
    bool countAsReimbursement = net.isPositive;
    final noteCtrl = TextEditingController(
      text: net.isPositive
          ? 'Payment received via UPI'
          : 'Payment sent via UPI',
    );

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isFull = (Money.tryParse(ctrl.text) ?? Money.zero) >= absNet;

            return SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.lg,
                left: AppSpacing.md,
                right: AppSpacing.md,
                top: AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.payment_rounded,
                        color: colors.secondaryContainer,
                        size: 22,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Record Payment',
                        style: AppTextStyles.titleMd(color: colors.onSurface),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    net.isPositive
                        ? '${widget.personName} is paying back debt (Current balance: ${formatCurrency(absNet, currencyCode)})'
                        : 'You are repaying debt to ${widget.personName} (Current balance: ${formatCurrency(absNet, currencyCode)})',
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: ctrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: AppTextStyles.displayLg(color: colors.onSurface)
                        .copyWith(fontSize: 28),
                    decoration: InputDecoration(
                      labelText: 'Amount Paid',
                      prefixText: '₹ ',
                      filled: true,
                      fillColor: colors.surfaceContainerLowest,
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => ctrl.clear(),
                      ),
                    ),
                    autofocus: true,
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          label: Text(
                            'Full: ${formatCurrencyWhole(absNet, currencyCode)}',
                          ),
                          onPressed: () {
                            ctrl.text = absNet.toDecimalString();
                            setSheetState(() {});
                          },
                        ),
                        if (absNet > Money.fromMajor(200)) ...[
                          const SizedBox(width: AppSpacing.xs),
                          ActionChip(
                            label: const Text('₹100'),
                            onPressed: () {
                              ctrl.text = '100.00';
                              setSheetState(() {});
                            },
                          ),
                        ],
                        if (absNet > Money.fromMajor(500)) ...[
                          const SizedBox(width: AppSpacing.xs),
                          ActionChip(
                            label: const Text('₹500'),
                            onPressed: () {
                              ctrl.text = '500.00';
                              setSheetState(() {});
                            },
                          ),
                        ],
                        if (absNet > Money.fromMajor(1000)) ...[
                          const SizedBox(width: AppSpacing.xs),
                          ActionChip(
                            label: Text(
                              formatCurrency(
                                Money.fromMajor(1000),
                                currencyCode,
                              ),
                            ),
                            onPressed: () {
                              ctrl.text = '1000.00';
                              setSheetState(() {});
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'PAYMENT METHOD',
                    style: AppTextStyles.labelCaps(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    children:
                        ['UPI', 'Cash', 'Bank Transfer', 'Other'].map((mode) {
                      final isSelected = paymentMode == mode;
                      return ChoiceChip(
                        label: Text(mode),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setSheetState(() {
                              paymentMode = mode;
                              noteCtrl.text = net.isPositive
                                  ? 'Payment received via $mode'
                                  : 'Payment sent via $mode';
                            });
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (Optional)',
                      hintText: 'e.g., GPay transaction',
                    ),
                  ),
                  if (net.isPositive) ...[
                    const SizedBox(height: AppSpacing.xs),
                    CheckboxListTile(
                      value: countAsReimbursement,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'Count as split reimbursement in Insights',
                        style: AppTextStyles.bodySm(color: colors.onSurface),
                      ),
                      onChanged: (v) {
                        setSheetState(() => countAsReimbursement = v ?? true);
                      },
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    onPressed: () {
                      final val = Money.tryParse(ctrl.text) ?? Money.zero;
                      if (!val.isPositive) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter a valid amount.'),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(ctx, {
                        'amount': val,
                        'isFull': isFull,
                        'note': noteCtrl.text.trim(),
                        'mode': paymentMode,
                        'reimburse': countAsReimbursement,
                      });
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.secondaryContainer,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                    ),
                    child: Text(
                      isFull ? 'Confirm Full Settlement' : 'Save Payment',
                      style: AppTextStyles.bodyLg(
                        color: colors.onSecondaryContainer,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (result != null && mounted && !_isProcessing) {
      _rebuild(() {
        _isSettlingAll = true;
        _isProcessing = true;
      });
      try {
        AppHaptics.heavyImpact();
        final repo = ref.read(ledgerRepositoryProvider);
        final amount = result['amount'] as Money;
        final isFull = result['isFull'] as bool;
        final note = result['note'] as String;
        final shouldReimburse = result['reimburse'] as bool? ?? false;
        final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;

        if (userId == null) return;

        if (isFull || amount == absNet) {
          for (final entry in active) {
            await NotificationService().cancelLedgerReminders(entry.id);
          }
          await repo.settleAllForPerson(widget.personId);

          await repo.insertEntry(
            LedgerEntry(
              id: '',
              userId: userId,
              personId: widget.personId,
              amount: absNet,
              direction: net.isPositive
                  ? LedgerDirection.iOwe
                  : LedgerDirection.owedToMe,
              date: DateTime.now(),
              note: note.isNotEmpty ? note : 'Full Settlement',
              isSettled: true,
              createdAt: DateTime.now(),
            ),
          );
        } else {
          final direction =
              net.isPositive ? LedgerDirection.iOwe : LedgerDirection.owedToMe;
          await repo.insertEntry(
            LedgerEntry(
              id: '',
              userId: userId,
              personId: widget.personId,
              amount: amount,
              direction: direction,
              date: DateTime.now(),
              note: note.isNotEmpty ? note : 'Partial Payment',
              isSettled: false,
              createdAt: DateTime.now(),
            ),
          );
        }

        ref.invalidate(ledgerEntriesProvider(widget.personId));
        ref.invalidate(ledgerPeopleProvider);
        ref.invalidate(unsettledEntriesWithPersonProvider);

        if (shouldReimburse && net.isPositive) {
          await ref
              .read(splitReimbursementProvider.notifier)
              .recordReimbursement(
                entryId:
                    'settle_${widget.personId}_${DateTime.now().millisecondsSinceEpoch}',
                personName: widget.personName,
                amount: amount,
              );
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isFull
                    ? 'Settled balance with ${widget.personName}'
                    : 'Recorded payment of ${formatCurrency(amount, currencyCode)}',
              ),
              backgroundColor: colors.secondaryContainer,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to record payment: $e')),
          );
        }
      } finally {
        if (mounted) {
          _rebuild(() {
            _isSettlingAll = false;
            _isProcessing = false;
          });
        }
      }
    }
  }
}
