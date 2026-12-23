part of 'person_detail_screen.dart';

extension _PersonDetailActions on _PersonDetailScreenState {
  Future<void> _savePhone(String phone) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = phone.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('ledger_phone_${widget.personId}');
      if (mounted) _rebuild(() => _storedPhone = null);
    } else {
      await prefs.setString('ledger_phone_${widget.personId}', cleaned);
      if (mounted) _rebuild(() => _storedPhone = cleaned);
    }
  }

  Future<void> _saveContactUpi(String upi) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = upi.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('ledger_upi_${widget.personId}');
      if (mounted) _rebuild(() => _storedContactUpi = null);
    } else {
      await prefs.setString('ledger_upi_${widget.personId}', cleaned);
      if (mounted) _rebuild(() => _storedContactUpi = cleaned);
    }
  }

  Future<void> _saveMyUpi(String upi) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = upi.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('my_upi_id');
      if (mounted) _rebuild(() => _myUpiId = null);
    } else {
      await prefs.setString('my_upi_id', cleaned);
      if (mounted) _rebuild(() => _myUpiId = cleaned);
    }
  }

  Future<void> _editPhoneFromHeader() async {
    AppHaptics.selectionClick();
    final updated = await _promptPhoneDialog(allowRemove: true);
    if (updated != null) {
      await _savePhone(updated);
    }
  }

  Uri _buildUpiUri({
    required String payeeVpa,
    required String payeeName,
    required Money amount,
    required String currencyCode,
  }) {
    return Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': payeeVpa,
        'pn': payeeName,
        'am': amount.toDecimalString(),
        'cu': currencyCode,
        'tn': 'Artha settlement',
      },
    );
  }

  Future<void> _launchPayViaUpi(Money absAmount) async {
    AppHaptics.mediumImpact();
    var vpa = _storedContactUpi;
    if (vpa == null || vpa.isEmpty) {
      final entered = await _promptUpiDialog(
        title: 'Enter ${widget.personName}’s UPI ID',
        subtitle: 'Saved locally on your device for 1-tap UPI settlements.',
      );
      if (entered == null) return;
      await _saveContactUpi(entered);
      vpa = entered;
    }

    final currencyCode = ref.read(currencyProvider);
    final uri = _buildUpiUri(
      payeeVpa: vpa,
      payeeName: widget.personName,
      amount: absAmount,
      currencyCode: currencyCode,
    );

    try {
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No compatible UPI app found on device.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open UPI payment app.')),
        );
      }
    }
  }

  Future<void> _makeCall() async {
    AppHaptics.mediumImpact();
    final phone = _storedPhone;
    if (phone == null || phone.isEmpty) {
      final entered = await _promptPhoneDialog();
      if (entered == null || entered.isEmpty) return;
      await _savePhone(entered);
      _callNumber(entered);
    } else {
      _callNumber(phone);
    }
  }

  Future<void> _callNumber(String phone) async {
    final uri = Uri.parse('tel:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open phone dialer.')),
        );
      }
    }
  }

  Future<void> _sendSms() async {
    AppHaptics.mediumImpact();
    final phone = _storedPhone;
    if (phone == null || phone.isEmpty) {
      final entered = await _promptPhoneDialog();
      if (entered == null || entered.isEmpty) return;
      await _savePhone(entered);
      _smsNumber(entered);
    } else {
      _smsNumber(phone);
    }
  }

  Future<void> _smsNumber(String phone) async {
    final uri = Uri.parse('sms:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open messaging app.')),
        );
      }
    }
  }

  void _openWhatsAppReminder(
    List<LedgerEntry> activeEntries,
    Money netBalance,
  ) {
    WhatsAppReminderSheet.show(
      context: context,
      personName: widget.personName,
      phone: _storedPhone,
      netBalance: netBalance,
      unsettledEntries: activeEntries,
      currencyCode: ref.read(currencyProvider),
      onPhoneSaved: _savePhone,
    );
  }

  Future<void> _shareSummary(
    List<LedgerEntry> activeEntries,
    Money netBalance,
  ) async {
    AppHaptics.selectionClick();
    final currencyCode = ref.read(currencyProvider);
    final absNet = netBalance.abs();

    final buffer = StringBuffer();
    buffer.writeln('Artha Ledger Summary: ${widget.personName}');
    buffer.writeln('────────────────────────');
    if (netBalance.isPositive) {
      buffer.writeln(
        '👉 Net Balance: ${formatCurrency(absNet, currencyCode)} (${widget.personName} owes you)',
      );
    } else if (netBalance.isNegative) {
      buffer.writeln(
        '👉 Net Balance: ${formatCurrency(absNet, currencyCode)} (You owe ${widget.personName})',
      );
    } else {
      buffer.writeln(
        '👉 Net Balance: ${formatCurrency(Money.zero, currencyCode)} (Fully Settled)',
      );
    }
    buffer.writeln('────────────────────────');

    if (activeEntries.isNotEmpty) {
      buffer.writeln('\nActive Unsettled Entries:');
      for (final e in activeEntries) {
        final dateStr = DateFormat('dd MMM').format(e.date);
        final dirStr = e.direction == LedgerDirection.owedToMe
            ? 'Owed to you'
            : 'You owe';
        final noteStr =
            e.note != null && e.note!.isNotEmpty ? ' (${e.note})' : '';
        buffer.writeln(
          '• $dateStr: ${formatCurrency(e.amount, currencyCode)}$noteStr — $dirStr',
        );
      }
    } else {
      buffer.writeln('\nAll entries are settled.');
    }

    buffer.writeln('\nShared via Artha Expense & Personal Ledger.');

    await Share.share(
      buffer.toString(),
      subject: 'Artha Ledger - ${widget.personName}',
    );
  }

  Future<void> _toggleSettleEntry(LedgerEntry entry) async {
    if (_isProcessing) return;
    _rebuild(() => _isProcessing = true);

    try {
      AppHaptics.selectionClick();
      final repo = ref.read(ledgerRepositoryProvider);
      final newSettleStatus = !entry.isSettled;
      await repo.settleEntry(entry.id, isSettled: newSettleStatus);

      if (newSettleStatus) {
        await NotificationService().cancelLedgerReminders(entry.id);
        if (entry.direction == LedgerDirection.owedToMe && mounted) {
          final currencyCode = ref.read(currencyProvider);
          final linkOffset = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: context.appColors.surfaceContainerHigh,
              title: const Text('Split Reimbursement?'),
              content: Text(
                'Count ${formatCurrency(entry.amount, currencyCode)} recovered from ${widget.personName} as a split reimbursement offset in Insights for this month?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Settle Only'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Count Offset'),
                ),
              ],
            ),
          );
          if (linkOffset == true) {
            await ref
                .read(splitReimbursementProvider.notifier)
                .recordReimbursement(
                  entryId: entry.id,
                  personName: widget.personName,
                  amount: entry.amount,
                );
          }
        }
      } else {
        await ref
            .read(splitReimbursementProvider.notifier)
            .removeByEntryId(entry.id);
        await NotificationService().scheduleLedgerReminders(
          entryId: entry.id,
          entryDate: entry.date,
          personId: widget.personId,
          personName: widget.personName,
          amount: entry.amount,
          isOwedToMe: entry.direction == LedgerDirection.owedToMe,
        );
      }

      ref.invalidate(ledgerEntriesProvider(widget.personId));
      ref.invalidate(ledgerPeopleProvider);
      ref.invalidate(unsettledEntriesWithPersonProvider);
    } finally {
      if (mounted) _rebuild(() => _isProcessing = false);
    }
  }

  Future<void> _deleteEntry(LedgerEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: const Text('Delete Entry?'),
        content: const Text('This entry will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete',
              style: TextStyle(color: context.appColors.error),
            ),
          ),
        ],
      ),
    );
    if (ok == true && mounted && !_isProcessing) {
      _rebuild(() => _isProcessing = true);
      try {
        AppHaptics.mediumImpact();
        final repo = ref.read(ledgerRepositoryProvider);
        await NotificationService().cancelLedgerReminders(entry.id);
        await repo.deleteEntry(entry.id);

        final remaining = await repo.fetchEntriesForPerson(widget.personId);
        if (remaining.isEmpty && mounted) {
          await repo.deletePerson(widget.personId);
          ref.invalidate(ledgerPeopleProvider);
          if (mounted) context.pop();
        } else {
          ref.invalidate(ledgerEntriesProvider(widget.personId));
          ref.invalidate(ledgerPeopleProvider);
          ref.invalidate(unsettledEntriesWithPersonProvider);
        }
      } finally {
        if (mounted) _rebuild(() => _isProcessing = false);
      }
    }
  }
}
