part of 'person_detail_screen.dart';

extension _PersonDetailContactSheets on _PersonDetailScreenState {
  Future<String?> _promptPhoneDialog({bool allowRemove = false}) async {
    final ctrl = TextEditingController(text: _storedPhone ?? '');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text('Phone for ${widget.personName}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Phone Number',
            hintText: '+91 98765 43210',
          ),
        ),
        actions: [
          if (allowRemove && _storedPhone != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: Text(
                'Remove',
                style: TextStyle(color: context.appColors.error),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<String?> _promptUpiDialog({
    required String title,
    required String subtitle,
    String? initialValue,
  }) async {
    final ctrl = TextEditingController(text: initialValue ?? '');
    String? errorText;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: context.appColors.surfaceContainerHigh,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                subtitle,
                style: AppTextStyles.bodySm(
                  color: context.appColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'UPI ID (VPA)',
                  hintText: 'name@okaxis',
                  errorText: errorText,
                ),
                onChanged: (_) {
                  if (errorText != null) {
                    setDialogState(() => errorText = null);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = ctrl.text.trim();
                if (!val.contains('@') || val.contains(' ') || val.length < 5) {
                  setDialogState(
                    () => errorText = 'Enter a valid UPI ID (e.g. name@bank)',
                  );
                  return;
                }
                Navigator.pop(ctx, val);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReceiveQrModal(
    List<LedgerEntry> activeEntries,
    Money netBalance,
  ) async {
    AppHaptics.mediumImpact();
    var myVpa = _myUpiId;
    if (myVpa == null || myVpa.isEmpty) {
      final entered = await _promptUpiDialog(
        title: 'Set Your Receiving UPI ID',
        subtitle:
            'Stored locally to generate instant QR codes when people owe you.',
      );
      if (entered == null) return;
      await _saveMyUpi(entered);
      myVpa = entered;
    }

    if (!mounted) return;
    final currencyCode = ref.read(currencyProvider);
    final screenshotCtrl = ScreenshotController();
    var activeVpa = myVpa;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final colors = ctx.appColors;
            final upiUri = _buildUpiUri(
              payeeVpa: activeVpa,
              payeeName: widget.personName,
              amount: netBalance.abs(),
              currencyCode: currencyCode,
            );
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: colors.outlineVariant.withValues(alpha: 0.4),
                        borderRadius: AppRadius.pill,
                      ),
                    ),
                    Screenshot(
                      controller: screenshotCtrl,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh,
                          borderRadius: AppRadius.lgAll,
                          border: Border.all(color: colors.cardBorder),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Receive from ${widget.personName}',
                              style: AppTextStyles.titleMd(
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatCurrency(netBalance.abs(), currencyCode),
                              style: AppTextStyles.displayLg(
                                color: colors.secondaryContainer,
                              ).copyWith(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: QrImageView(
                                data: upiUri.toString(),
                                version: QrVersions.auto,
                                size: 200,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'UPI ID: $activeVpa',
                              style: AppTextStyles.bodySm(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextButton.icon(
                      onPressed: () async {
                        final updated = await _promptUpiDialog(
                          title: 'Update Receiving UPI ID',
                          subtitle: 'Used to generate dynamic payment QR codes.',
                          initialValue: activeVpa,
                        );
                        if (updated != null) {
                          await _saveMyUpi(updated);
                          setSheetState(() => activeVpa = updated);
                        }
                      },
                      icon: const Icon(Icons.edit_rounded, size: 16),
                      label: const Text('Change UPI ID'),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                final png = await screenshotCtrl.capture(
                                  pixelRatio: 2.5,
                                );
                                if (png == null) return;
                                final dir = await getTemporaryDirectory();
                                final file = File(
                                  '${dir.path}/artha_upi_${DateTime.now().millisecondsSinceEpoch}.png',
                                );
                                await file.writeAsBytes(png);
                                await Share.shareXFiles(
                                  [XFile(file.path)],
                                  text:
                                      'Scan to pay ${formatCurrency(netBalance.abs(), currencyCode)} via UPI ($activeVpa)',
                                );
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Could not share QR: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.share_rounded, size: 18),
                            label: const Text('Share QR'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showRecordPaymentSheet(
                                activeEntries,
                                netBalance,
                              );
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Mark Paid'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showPersonOptions(
    BuildContext context,
    WidgetRef ref,
    Money netBalance,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  Icons.phone_outlined,
                  color: context.appColors.onSurface,
                ),
                title: Text(
                  _storedPhone == null
                      ? 'Add Phone Number'
                      : 'Edit Phone Number',
                  style:
                      AppTextStyles.bodyLg(color: context.appColors.onSurface),
                ),
                subtitle: _storedPhone != null ? Text(_storedPhone!) : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _editPhoneFromHeader();
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.account_balance_wallet_outlined,
                  color: context.appColors.onSurface,
                ),
                title: Text(
                  _storedContactUpi == null
                      ? 'Set Contact UPI ID'
                      : 'Edit Contact UPI ID',
                  style:
                      AppTextStyles.bodyLg(color: context.appColors.onSurface),
                ),
                subtitle: _storedContactUpi != null
                    ? Text(_storedContactUpi!)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  final updated = await _promptUpiDialog(
                    title: 'Contact UPI ID for ${widget.personName}',
                    subtitle: 'Used for 1-tap Pay via UPI settlements.',
                    initialValue: _storedContactUpi,
                  );
                  if (updated != null) {
                    await _saveContactUpi(updated);
                  }
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.edit_rounded,
                  color: context.appColors.onSurface,
                ),
                title: Text(
                  'Edit Name',
                  style:
                      AppTextStyles.bodyLg(color: context.appColors.onSurface),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _showEditNameDialog(context, ref);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_rounded,
                  color: netBalance.isZero
                      ? context.appColors.error
                      : context.appColors.outline,
                ),
                title: Text(
                  'Delete Person',
                  style: AppTextStyles.bodyLg(
                    color: netBalance.isZero
                        ? context.appColors.error
                        : context.appColors.outline,
                  ),
                ),
                subtitle: !netBalance.isZero
                    ? Text(
                        'Cannot delete while balance is unsettled',
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant,
                        ),
                      )
                    : null,
                enabled: netBalance.isZero,
                onTap: netBalance.isZero
                    ? () {
                        Navigator.pop(ctx);
                        _confirmDelete(context, ref);
                      }
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}
