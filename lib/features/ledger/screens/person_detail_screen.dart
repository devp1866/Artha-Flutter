import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../widgets/monogram_avatar.dart';
import 'widgets/whatsapp_reminder_sheet.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';
import '../providers/split_reimbursement_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

class PersonDetailScreen extends ConsumerStatefulWidget {
  final String personId;
  final String personName;
  final String personEmoji;

  const PersonDetailScreen({
    super.key,
    required this.personId,
    required this.personName,
    required this.personEmoji,
  });

  @override
  ConsumerState<PersonDetailScreen> createState() =>
      _PersonDetailScreenState();
}

class _PersonDetailScreenState extends ConsumerState<PersonDetailScreen> {
  bool _isSettlingAll = false;
  bool _isProcessing = false;
  String _entryFilter = 'All';
  String? _storedPhone;
  String? _storedContactUpi;
  String? _myUpiId;

  @override
  void initState() {
    super.initState();
    _loadContactMeta();
  }

  void _loadContactMeta() {
    final prefs = ref.read(sharedPreferencesProvider);
    final phone = prefs.getString('ledger_phone_${widget.personId}');
    final contactUpi = prefs.getString('ledger_upi_${widget.personId}');
    final myUpi = prefs.getString('my_upi_id');
    _storedPhone = (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null;
    _storedContactUpi = (contactUpi != null && contactUpi.trim().isNotEmpty)
        ? contactUpi.trim()
        : null;
    _myUpiId = (myUpi != null && myUpi.trim().isNotEmpty) ? myUpi.trim() : null;
  }

  Future<void> _savePhone(String phone) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = phone.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('ledger_phone_${widget.personId}');
      if (mounted) setState(() => _storedPhone = null);
    } else {
      await prefs.setString('ledger_phone_${widget.personId}', cleaned);
      if (mounted) setState(() => _storedPhone = cleaned);
    }
  }

  Future<void> _saveContactUpi(String upi) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = upi.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('ledger_upi_${widget.personId}');
      if (mounted) setState(() => _storedContactUpi = null);
    } else {
      await prefs.setString('ledger_upi_${widget.personId}', cleaned);
      if (mounted) setState(() => _storedContactUpi = cleaned);
    }
  }

  Future<void> _saveMyUpi(String upi) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final cleaned = upi.trim();
    if (cleaned.isEmpty) {
      await prefs.remove('my_upi_id');
      if (mounted) setState(() => _myUpiId = null);
    } else {
      await prefs.setString('my_upi_id', cleaned);
      if (mounted) setState(() => _myUpiId = cleaned);
    }
  }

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

  Future<void> _editPhoneFromHeader() async {
    AppHaptics.selectionClick();
    final updated = await _promptPhoneDialog(allowRemove: true);
    if (updated != null) {
      await _savePhone(updated);
    }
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
          const SnackBar(content: Text('No compatible UPI app found on device.')),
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

  Future<void> _showReceiveQrModal(
    List<LedgerEntry> activeEntries,
    Money netBalance,
  ) async {
    AppHaptics.mediumImpact();
    var myVpa = _myUpiId;
    if (myVpa == null || myVpa.isEmpty) {
      final entered = await _promptUpiDialog(
        title: 'Set Your Receiving UPI ID',
        subtitle: 'Stored locally to generate instant QR codes when people owe you.',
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
                  AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg,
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
                              style: AppTextStyles.titleMd(color: colors.onSurface),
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
                              _showRecordPaymentSheet(activeEntries, netBalance);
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

  void _openWhatsAppReminder(List<LedgerEntry> activeEntries, Money netBalance) {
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

  void _showPersonOptions(BuildContext context, WidgetRef ref, Money netBalance) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.phone_outlined, color: context.appColors.onSurface),
                title: Text(
                  _storedPhone == null ? 'Add Phone Number' : 'Edit Phone Number',
                  style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                ),
                subtitle: _storedPhone != null ? Text(_storedPhone!) : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _editPhoneFromHeader();
                },
              ),
              ListTile(
                leading: Icon(Icons.account_balance_wallet_outlined,
                    color: context.appColors.onSurface),
                title: Text(
                  _storedContactUpi == null
                      ? 'Set Contact UPI ID'
                      : 'Edit Contact UPI ID',
                  style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                ),
                subtitle: _storedContactUpi != null ? Text(_storedContactUpi!) : null,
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
                leading: Icon(Icons.edit_rounded, color: context.appColors.onSurface),
                title: Text('Edit Name',
                    style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showEditNameDialog(context, ref);
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_rounded,
                    color: netBalance.isZero
                        ? context.appColors.error
                        : context.appColors.outline),
                title: Text('Delete Person',
                    style: AppTextStyles.bodyLg(
                        color: netBalance.isZero
                            ? context.appColors.error
                            : context.appColors.outline)),
                subtitle: !netBalance.isZero
                    ? Text('Cannot delete while balance is unsettled',
                        style: AppTextStyles.bodySm(
                            color: context.appColors.onSurfaceVariant))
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
              child: const Text('Cancel')),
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
              SnackBar(content: Text('Failed to update name: $e')));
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
            'Are you sure you want to delete ${widget.personName}? All their history will be permanently deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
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
              SnackBar(content: Text('Failed to delete: $e')));
        }
      }
    }
  }

  Future<void> _shareSummary(
      List<LedgerEntry> activeEntries, Money netBalance) async {
    AppHaptics.selectionClick();
    final currencyCode = ref.read(currencyProvider);
    final absNet = netBalance.abs();

    final buffer = StringBuffer();
    buffer.writeln('Artha Ledger Summary: ${widget.personName}');
    buffer.writeln('────────────────────────');
    if (netBalance.isPositive) {
      buffer.writeln(
          '👉 Net Balance: ${formatCurrency(absNet, currencyCode)} (${widget.personName} owes you)');
    } else if (netBalance.isNegative) {
      buffer.writeln(
          '👉 Net Balance: ${formatCurrency(absNet, currencyCode)} (You owe ${widget.personName})');
    } else {
      buffer.writeln(
          '👉 Net Balance: ${formatCurrency(Money.zero, currencyCode)} (Fully Settled)');
    }
    buffer.writeln('────────────────────────');

    if (activeEntries.isNotEmpty) {
      buffer.writeln('\nActive Unsettled Entries:');
      for (final e in activeEntries) {
        final dateStr = DateFormat('dd MMM').format(e.date);
        final dirStr = e.direction == LedgerDirection.owedToMe
            ? 'Owed to you'
            : 'You owe';
        final noteStr = e.note != null && e.note!.isNotEmpty
            ? ' (${e.note})'
            : '';
        buffer.writeln(
            '• $dateStr: ${formatCurrency(e.amount, currencyCode)}$noteStr — $dirStr');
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

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(ledgerEntriesProvider(widget.personId));
    final currencyCode = ref.watch(currencyProvider);

    final positiveColor = colors.secondaryContainer; // teal — they owe me
    final negativeColor = colors.error;              // red/coral — I owe them

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: colors.onSurface, size: 20),
          tooltip: 'Back to Ledger',
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.personName,
          style: AppTextStyles.titleMd(color: colors.onSurface),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.share_rounded, color: colors.onSurface),
            tooltip: 'Share Summary',
            onPressed: () {
              final entries = entriesAsync.value ?? [];
              final active = entries.where((e) => !e.isSettled).toList();
              Money net = Money.zero;
              for (final e in active) {
                net += e.direction == LedgerDirection.owedToMe
                    ? e.amount
                    : -e.amount;
              }
              _shareSummary(active, net);
            },
          ),
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: colors.onSurface),
            tooltip: 'More options',
            onPressed: () {
              final entries = entriesAsync.value ?? [];
              Money net = Money.zero;
              for (final e in entries.where((e) => !e.isSettled)) {
                net += e.direction == LedgerDirection.owedToMe
                    ? e.amount
                    : -e.amount;
              }
              _showPersonOptions(context, ref, net);
            },
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: entriesAsync.when(
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load entries.',
          onRetry: () =>
              ref.invalidate(ledgerEntriesProvider(widget.personId)),
        ),
        data: (allEntries) {
          final sortedAll = [...allEntries]
            ..sort((a, b) => b.date.compareTo(a.date));
          final sorted = sortedAll.where((e) {
            switch (_entryFilter) {
              case 'Gave':
                return e.direction == LedgerDirection.owedToMe;
              case 'Received':
                return e.direction == LedgerDirection.iOwe;
              case 'Unsettled':
                return !e.isSettled;
              default:
                return true;
            }
          }).toList();

          final activeEntries =
              allEntries.where((e) => !e.isSettled).toList();

          Money net = Money.zero;
          for (final e in activeEntries) {
            net += e.direction == LedgerDirection.owedToMe
                ? e.amount
                : -e.amount;
          }

          final hasUnsettled = activeEntries.isNotEmpty;

          return Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).padding.bottom + 120),
                child: Column(
                  children: [
                    // ── Hero Header Card ──────────────────────────────────────
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        border: Border(
                          bottom: BorderSide(color: colors.cardBorder),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.lg,
                          AppSpacing.md,
                          AppSpacing.xl),
                      child: Column(
                        children: [
                          // Samsung / iOS Style Monogram Avatar
                          MonogramAvatar(
                            name: widget.personName,
                            radius: 38,
                            fontSize: 24,
                          ),
                          const SizedBox(height: AppSpacing.xs + 2),

                          // Saved Phone Number + Inline Edit / Add
                          InkWell(
                            onTap: _editPhoneFromHeader,
                            borderRadius: AppRadius.pill,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: AppRadius.pill,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.phone_outlined,
                                    size: 13,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _storedPhone ?? 'Add phone number',
                                    style: AppTextStyles.bodySm(
                                      color: _storedPhone != null
                                          ? colors.onSurface
                                          : colors.onSurfaceVariant,
                                    ).copyWith(fontSize: 12),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.edit_rounded,
                                    size: 12,
                                    color: colors.primary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // Direction Label Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: (net.isPositive ? positiveColor : negativeColor)
                                  .withValues(alpha: 0.14),
                              borderRadius: AppRadius.pill,
                              border: Border.all(
                                color: (net.isPositive ? positiveColor : negativeColor)
                                    .withValues(alpha: 0.3),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  net.isPositive
                                      ? Icons.trending_up_rounded
                                      : net.isNegative
                                          ? Icons.trending_down_rounded
                                          : Icons.check_circle_outline_rounded,
                                  size: 14,
                                  color: net.isPositive
                                      ? positiveColor
                                      : net.isNegative
                                          ? negativeColor
                                          : colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  net.isPositive
                                      ? '${widget.personName} owes you'
                                      : net.isNegative
                                          ? 'You owe ${widget.personName}'
                                          : 'All settled up',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: net.isPositive
                                        ? positiveColor
                                        : net.isNegative
                                            ? negativeColor
                                            : colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // Hero balance
                          Text(
                            net.isZero
                                ? formatCurrency(Money.zero, currencyCode)
                                : '${net.isPositive ? '+' : '-'}${formatCurrency(net.abs(), currencyCode)}',
                            style: AppTextStyles.displayLg(
                              color: net.isPositive
                                  ? positiveColor
                                  : net.isNegative
                                      ? negativeColor
                                      : colors.onSurface,
                            ).copyWith(
                              fontSize: 38,
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // Multi-channel Communication & Settlement Strip
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _QuickActionPill(
                                icon: Icons.phone_rounded,
                                label: 'Call',
                                onTap: _makeCall,
                              ),
                              _QuickActionPill(
                                icon: Icons.message_rounded,
                                label: 'SMS',
                                onTap: _sendSms,
                              ),
                              _QuickActionPill(
                                icon: Icons.chat_bubble_rounded,
                                label: 'WhatsApp',
                                color: const Color(0xFF25D366),
                                onTap: () => _openWhatsAppReminder(activeEntries, net),
                              ),
                              _QuickActionPill(
                                icon: Icons.share_outlined,
                                label: 'Statement',
                                onTap: () => _shareSummary(activeEntries, net),
                              ),
                              if (net.isNegative)
                                _QuickActionPill(
                                  icon: Icons.qr_code_scanner_rounded,
                                  label: 'Pay via UPI',
                                  color: negativeColor,
                                  onTap: () => _launchPayViaUpi(net.abs()),
                                ),
                              if (net.isPositive)
                                _QuickActionPill(
                                  icon: Icons.qr_code_rounded,
                                  label: 'Receive QR',
                                  color: positiveColor,
                                  onTap: () => _showReceiveQrModal(activeEntries, net),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ── Transaction History ──────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Transaction History',
                                style: AppTextStyles.bodyLg(
                                        color: colors.onSurface)
                                    .copyWith(fontWeight: FontWeight.w600),
                              ),
                              const Spacer(),
                              Text(
                                '${allEntries.length} ${allEntries.length == 1 ? 'entry' : 'entries'}',
                                style: AppTextStyles.bodySm(
                                    color: colors.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // Horizontal Filter Pills
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            child: Row(
                              children: [
                                for (final f in const [
                                  'All',
                                  'Gave',
                                  'Received',
                                  'Unsettled'
                                ])
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        right: AppSpacing.xs),
                                    child: InkWell(
                                      onTap: () {
                                        AppHaptics.selectionClick();
                                        setState(() => _entryFilter = f);
                                      },
                                      borderRadius: AppRadius.pill,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                            vertical: AppSpacing.xs + 1),
                                        decoration: BoxDecoration(
                                          color: _entryFilter == f
                                              ? colors.secondaryContainer
                                                  .withValues(alpha: 0.16)
                                              : colors.surfaceContainerHigh,
                                          borderRadius: AppRadius.pill,
                                          border: Border.all(
                                            color: _entryFilter == f
                                                ? colors.secondaryContainer
                                                : colors.cardBorder,
                                          ),
                                        ),
                                        child: Text(
                                          f,
                                          style: AppTextStyles.bodySm(
                                            color: _entryFilter == f
                                                ? colors.secondaryContainer
                                                : colors.onSurfaceVariant,
                                          ).copyWith(
                                            fontWeight: _entryFilter == f
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          if (sorted.isEmpty)
                            _EmptyHistory()
                          else
                            Container(
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: AppRadius.lgAll,
                                border:
                                    Border.all(color: colors.cardBorder),
                              ),
                              child: ClipRRect(
                                borderRadius: AppRadius.lgAll,
                                child: Column(
                                  children: List.generate(sorted.length, (i) {
                                    final entry = sorted[i];
                                    final isLast = i == sorted.length - 1;
                                    return Column(
                                      children: [
                                        Dismissible(
                                          key: ValueKey(entry.id),
                                          direction:
                                              DismissDirection.endToStart,
                                          background: Container(
                                            color: colors.errorContainer,
                                            alignment: Alignment.centerRight,
                                            padding: const EdgeInsets.only(
                                                right: 20),
                                            child: Icon(
                                                Icons.delete_outline,
                                                color: colors
                                                    .onErrorContainer),
                                          ),
                                          confirmDismiss: (_) async {
                                            _deleteEntry(entry);
                                            return false;
                                          },
                                          child: _EntryRow(
                                            entry: entry,
                                            currencyCode: currencyCode,
                                            positiveColor: positiveColor,
                                            negativeColor: negativeColor,
                                            onTap: () => context.push(
                                              '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                                              extra: entry,
                                            ),
                                            onSettle: () =>
                                                _toggleSettleEntry(entry),
                                            onDelete: () =>
                                                _deleteEntry(entry),
                                          ),
                                        ),
                                        if (!isLast)
                                          Divider(
                                            height: 1,
                                            indent: AppSpacing.md,
                                            endIndent: AppSpacing.md,
                                            color: colors.outlineVariant
                                                .withValues(alpha: 0.25),
                                          ),
                                      ],
                                    );
                                  }),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Sticky Bottom Action Bar ─────────────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow
                            .withValues(alpha: 0.92),
                        border: Border(
                          top: BorderSide(color: colors.cardBorder),
                        ),
                      ),
                      padding: EdgeInsets.only(
                        top: AppSpacing.md,
                        left: AppSpacing.md,
                        right: AppSpacing.md,
                        bottom: MediaQuery.of(context).padding.bottom +
                            AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          // Add Entry
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                AppHaptics.lightImpact();
                                context.push(
                                  '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                                );
                              },
                              icon: Icon(Icons.add_rounded,
                                  color: colors.onSurface, size: 20),
                              label: Text('Add Entry',
                                  style: AppTextStyles.bodyLg(
                                      color: colors.onSurface)),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md - 2),
                                side: BorderSide(color: colors.outlineVariant),
                                shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.lgAll),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),

                          // Record Payment / Settle Up
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: hasUnsettled && !_isSettlingAll
                                  ? () => _showRecordPaymentSheet(
                                      activeEntries, net)
                                  : null,
                              icon: _isSettlingAll
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white),
                                    )
                                  : const Icon(Icons.payment_rounded,
                                      size: 18),
                              label: Text(
                                hasUnsettled
                                    ? 'Record Payment'
                                    : 'All Settled',
                                style: AppTextStyles.bodyLg(
                                    color: hasUnsettled
                                        ? colors.onPrimaryContainer
                                        : colors.onSurfaceVariant),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: hasUnsettled
                                    ? colors.secondaryContainer
                                    : colors.surfaceContainerHigh,
                                disabledBackgroundColor:
                                    colors.surfaceContainerHigh,
                                padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md - 2),
                                shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.lgAll),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleSettleEntry(LedgerEntry entry) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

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
      if (mounted) setState(() => _isProcessing = false);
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
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete',
                style: TextStyle(color: context.appColors.error)),
          ),
        ],
      ),
    );
    if (ok == true && mounted && !_isProcessing) {
      setState(() => _isProcessing = true);
      try {
        AppHaptics.mediumImpact();
        final repo = ref.read(ledgerRepositoryProvider);
        await NotificationService().cancelLedgerReminders(entry.id);
        await repo.deleteEntry(entry.id);

        final remaining =
            await repo.fetchEntriesForPerson(widget.personId);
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
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _showRecordPaymentSheet(
      List<LedgerEntry> active, Money net) async {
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

            return Padding(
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
                      Icon(Icons.payment_rounded,
                          color: colors.secondaryContainer, size: 22),
                      const SizedBox(width: AppSpacing.sm),
                      Text('Record Payment',
                          style: AppTextStyles.titleMd(color: colors.onSurface)),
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

                  // Amount Field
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

                  // Quick Amount Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          label: Text('Full: ${formatCurrencyWhole(absNet, currencyCode)}'),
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
                            label: Text(formatCurrency(Money.fromMajor(1000), currencyCode)),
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

                  // Payment Mode Selector
                  Text('PAYMENT METHOD',
                      style: AppTextStyles.labelCaps(
                          color: colors.onSurfaceVariant)),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    children: ['UPI', 'Cash', 'Bank Transfer', 'Other'].map((mode) {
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

                  // Note Field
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
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Please enter a valid amount.')));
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
                          vertical: AppSpacing.md),
                    ),
                    child: Text(
                      isFull ? 'Confirm Full Settlement' : 'Save Payment',
                      style: AppTextStyles.bodyLg(
                          color: colors.onSecondaryContainer)
                          .copyWith(fontWeight: FontWeight.w600),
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
      setState(() {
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
          // Full settlement
          for (final entry in active) {
            await NotificationService().cancelLedgerReminders(entry.id);
          }
          await repo.settleAllForPerson(widget.personId);

          // Audit record
          await repo.insertEntry(LedgerEntry(
            id: '',
            userId: userId,
            personId: widget.personId,
            amount: absNet,
            direction:
                net.isPositive ? LedgerDirection.iOwe : LedgerDirection.owedToMe,
            date: DateTime.now(),
            note: note.isNotEmpty ? note : 'Full Settlement',
            isSettled: true,
            createdAt: DateTime.now(),
          ));
        } else {
          // Partial repayment: creates offsetting entry without deleting past records
          final direction =
              net.isPositive ? LedgerDirection.iOwe : LedgerDirection.owedToMe;
          await repo.insertEntry(LedgerEntry(
            id: '',
            userId: userId,
            personId: widget.personId,
            amount: amount,
            direction: direction,
            date: DateTime.now(),
            note: note.isNotEmpty ? note : 'Partial Payment',
            isSettled: false,
            createdAt: DateTime.now(),
          ));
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
              content: Text(isFull
                  ? 'Settled balance with ${widget.personName}'
                  : 'Recorded payment of ${formatCurrency(amount, currencyCode)}'),
              backgroundColor: colors.secondaryContainer,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to record payment: $e')));
        }
      } finally {
        if (mounted) {
          setState(() {
            _isSettlingAll = false;
            _isProcessing = false;
          });
        }
      }
    }
  }
}

// ─────────────────────────────────────────────
// Timeline-Style Entry Row
// ─────────────────────────────────────────────
class _EntryRow extends StatelessWidget {
  final LedgerEntry entry;
  final String currencyCode;
  final Color positiveColor;
  final Color negativeColor;
  final VoidCallback onSettle;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const _EntryRow({
    required this.entry,
    required this.currencyCode,
    required this.positiveColor,
    required this.negativeColor,
    required this.onSettle,
    required this.onDelete,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isPositive = entry.direction == LedgerDirection.owedToMe;
    final isSettled = entry.isSettled;
    final directionColor = isSettled
        ? colors.outline
        : (isPositive ? positiveColor : negativeColor);

    return InkWell(
      onTap: onTap,
      onLongPress: onSettle,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm + 4),
        child: Row(
          children: [
            // Icon
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color:
                    directionColor.withValues(alpha: isSettled ? 0.08 : 0.16),
                borderRadius: AppRadius.mdAll,
                border: Border.all(
                  color: directionColor.withValues(alpha: isSettled ? 0.2 : 0.4),
                  width: 1.2,
                ),
              ),
              child: Icon(
                isSettled
                    ? Icons.check_circle_outline_rounded
                    : isPositive
                        ? Icons.arrow_outward_rounded
                        : Icons.arrow_downward_rounded,
                color: directionColor,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.md),

            // Note + Date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.note != null && entry.note!.isNotEmpty
                        ? entry.note!
                        : (isPositive ? 'You gave' : 'You received'),
                    style: AppTextStyles.bodyLg(
                      color: isSettled
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ).copyWith(
                      fontWeight: FontWeight.w600,
                      decoration: isSettled
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMM, yyyy').format(entry.date),
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),

            // Amount + Status Pill
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isPositive ? '+' : '-'}${formatCurrency(entry.amount, currencyCode)}',
                  style: AppTextStyles.dataMono(color: directionColor).copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                InkWell(
                  onTap: onSettle,
                  borderRadius: AppRadius.pill,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isSettled
                          ? colors.surfaceContainer
                          : colors.surfaceContainerHighest,
                      borderRadius: AppRadius.pill,
                      border: Border.all(
                        color: isSettled
                            ? colors.outlineVariant
                            : colors.cardBorder,
                      ),
                    ),
                    child: Text(
                      isSettled ? '✓ Settled' : 'Unsettled',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isSettled
                            ? colors.outline
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
class _EmptyHistory extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, size: 48, color: colors.outline),
            const SizedBox(height: AppSpacing.md),
            Text('No entries in this view',
                style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text('Tap "+ Add Entry" to record a new transaction.',
                style: AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final itemColor = color ?? colors.onSurface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.pill,
        onTap: () {
          AppHaptics.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: AppRadius.pill,
            border: Border.all(
              color: color != null
                  ? color!.withValues(alpha: 0.35)
                  : colors.cardBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: itemColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTextStyles.bodySm(color: itemColor)
                    .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
