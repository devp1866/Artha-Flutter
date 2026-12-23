import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/app_haptics.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../models/ledger_entry.dart';

enum ReminderTone {
  casual,
  direct,
  statement,
}

/// Modal bottom sheet allowing users to select between polite, context-aware
/// WhatsApp reminder templates and launch WhatsApp natively with 1 tap.
class WhatsAppReminderSheet extends StatefulWidget {
  final String personName;
  final String? initialPhone;
  final Money netBalance;
  final List<LedgerEntry> unsettledEntries;
  final String currencyCode;
  final ValueChanged<String>? onPhoneSaved;

  const WhatsAppReminderSheet({
    super.key,
    required this.personName,
    this.initialPhone,
    required this.netBalance,
    required this.unsettledEntries,
    required this.currencyCode,
    this.onPhoneSaved,
  });

  static Future<void> show({
    required BuildContext context,
    required String personName,
    String? phone,
    required Money netBalance,
    required List<LedgerEntry> unsettledEntries,
    required String currencyCode,
    ValueChanged<String>? onPhoneSaved,
  }) {
    AppHaptics.selectionClick();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => WhatsAppReminderSheet(
        personName: personName,
        initialPhone: phone,
        netBalance: netBalance,
        unsettledEntries: unsettledEntries,
        currencyCode: currencyCode,
        onPhoneSaved: onPhoneSaved,
      ),
    );
  }

  @override
  State<WhatsAppReminderSheet> createState() => _WhatsAppReminderSheetState();
}

class _WhatsAppReminderSheetState extends State<WhatsAppReminderSheet> {
  ReminderTone _selectedTone = ReminderTone.casual;
  late final TextEditingController _phoneCtrl;
  bool _isLaunching = false;

  @override
  void initState() {
    super.initState();
    _phoneCtrl = TextEditingController(text: widget.initialPhone ?? '');
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  String _cleanPhoneNumber(String input) {
    return input.replaceAll(RegExp(r'[^0-9+]'), '');
  }

  String _generateMessage(ReminderTone tone) {
    final absAmount = formatCurrency(widget.netBalance.abs(), widget.currencyCode);
    final isDebtor = widget.netBalance.isPositive; // they owe user
    final recentNote = widget.unsettledEntries.isNotEmpty &&
            widget.unsettledEntries.first.note != null &&
            widget.unsettledEntries.first.note!.isNotEmpty
        ? widget.unsettledEntries.first.note!
        : 'recent expenses';

    switch (tone) {
      case ReminderTone.casual:
        return isDebtor
            ? 'Hey ${widget.personName}! Just balancing my monthly expenses on Artha. Whenever you get a moment, here\'s the pending $absAmount from our $recentNote. Thanks! 🙏'
            : 'Hey ${widget.personName}! Just checking my Artha ledger. I have a pending balance of $absAmount to send you for $recentNote. Let me know your UPI / preferred payment mode! 👍';

      case ReminderTone.direct:
        return isDebtor
            ? 'Hi ${widget.personName}, friendly reminder regarding the pending balance of $absAmount on Artha. Let me know once settled. Cheers!'
            : 'Hi ${widget.personName}, reminder to settle our pending balance of $absAmount on Artha. Let me know how you\'d like to receive it.';

      case ReminderTone.statement:
        final dateStr = DateFormat('d MMM yyyy').format(DateTime.now());
        final buffer = StringBuffer();
        buffer.writeln('📋 *Ledger Statement for ${widget.personName}*');
        buffer.writeln('📅 Date: $dateStr');
        buffer.writeln('💰 *Net Pending: $absAmount*\n');
        buffer.writeln('*Unsettled Transactions:*');
        for (final e in widget.unsettledEntries.take(5)) {
          final note = e.note?.isNotEmpty == true ? e.note! : 'Transaction';
          final d = DateFormat('dd MMM').format(e.date);
          buffer.writeln('• $d: $note - ${formatCurrency(e.amount, widget.currencyCode)}');
        }
        if (widget.unsettledEntries.length > 5) {
          buffer.writeln('...and ${widget.unsettledEntries.length - 5} more items.');
        }
        buffer.writeln('\n_Shared via Artha Expense & Personal Ledger_');
        return buffer.toString();
    }
  }

  Future<void> _launchWhatsApp() async {
    setState(() => _isLaunching = true);
    AppHaptics.mediumImpact();

    final message = _generateMessage(_selectedTone);
    final phone = _cleanPhoneNumber(_phoneCtrl.text.trim());

    if (phone.isNotEmpty && phone != widget.initialPhone) {
      widget.onPhoneSaved?.call(phone);
    }

    final encodedMsg = Uri.encodeComponent(message);

    try {
      Uri targetUri;
      if (phone.isNotEmpty) {
        // Remove leading '+' for WhatsApp URL schemes
        final cleanDigits = phone.startsWith('+') ? phone.substring(1) : phone;
        targetUri = Uri.parse('whatsapp://send?phone=$cleanDigits&text=$encodedMsg');
      } else {
        targetUri = Uri.parse('whatsapp://send?text=$encodedMsg');
      }

      bool launched = false;
      if (await canLaunchUrl(targetUri)) {
        launched = await launchUrl(targetUri, mode: LaunchMode.externalApplication);
      }

      if (!launched) {
        // Fallback to web WhatsApp URL if app scheme fails
        final webUri = phone.isNotEmpty
            ? Uri.parse('https://api.whatsapp.com/send?phone=${phone.replaceAll('+', '')}&text=$encodedMsg')
            : Uri.parse('https://api.whatsapp.com/send?text=$encodedMsg');

        if (await canLaunchUrl(webUri)) {
          launched = await launchUrl(webUri, mode: LaunchMode.externalApplication);
        }
      }

      // If WhatsApp is still unreachable, gracefully fall back to native system Share sheet
      if (!launched) {
        await Share.share(
          message,
          subject: 'Artha Ledger - ${widget.personName}',
        );
      } else {
        AppHaptics.success();
        if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      // Graceful fallback to share sheet
      await Share.share(
        message,
        subject: 'Artha Ledger - ${widget.personName}',
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isLaunching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final message = _generateMessage(_selectedTone);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.outlineVariant.withValues(alpha: 0.4),
                    borderRadius: AppRadius.pill,
                  ),
                ),
              ),

              // Header
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF25D366).withValues(alpha: 0.15),
                    ),
                    child: const Icon(
                      Icons.chat_bubble_rounded,
                      color: Color(0xFF25D366),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'WhatsApp Reminder',
                          style: AppTextStyles.titleMd(color: colors.onSurface),
                        ),
                        Text(
                          'Send polite reminder to ${widget.personName}',
                          style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.md),

              // Phone number input field (optional)
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadius.mdValue),
                  border: Border.all(color: colors.cardBorder),
                ),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.phone_outlined, size: 18, color: colors.onSurfaceVariant),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        style: AppTextStyles.bodySm(color: colors.onSurface),
                        decoration: InputDecoration(
                          hintText: 'Enter phone with country code (e.g. +91 98765 43210)',
                          hintStyle: AppTextStyles.bodyXs(
                            color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              // Tone selector chips
              Text(
                'SELECT REMINDER TONE',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  _ToneChip(
                    label: 'Casual & Friendly',
                    icon: Icons.sentiment_satisfied_alt_rounded,
                    isSelected: _selectedTone == ReminderTone.casual,
                    onTap: () => setState(() => _selectedTone = ReminderTone.casual),
                  ),
                  const SizedBox(width: 8),
                  _ToneChip(
                    label: 'Direct',
                    icon: Icons.send_rounded,
                    isSelected: _selectedTone == ReminderTone.direct,
                    onTap: () => setState(() => _selectedTone = ReminderTone.direct),
                  ),
                  const SizedBox(width: 8),
                  _ToneChip(
                    label: 'Statement',
                    icon: Icons.receipt_long_rounded,
                    isSelected: _selectedTone == ReminderTone.statement,
                    onTap: () => setState(() => _selectedTone = ReminderTone.statement),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.md),

              // Message Preview Card
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadius.mdValue),
                  border: Border.all(
                    color: const Color(0xFF25D366).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.preview_rounded, size: 14, color: Color(0xFF25D366)),
                        const SizedBox(width: 4),
                        Text(
                          'MESSAGE PREVIEW',
                          style: AppTextStyles.labelCaps(color: const Color(0xFF25D366))
                              .copyWith(fontSize: 9),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: AppTextStyles.bodySm(color: colors.onSurface),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.lg),

              // Send Action Button
              FilledButton.icon(
                onPressed: _isLaunching ? null : _launchWhatsApp,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                ),
                icon: _isLaunching
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isLaunching ? 'Opening WhatsApp...' : 'Send via WhatsApp',
                  style: AppTextStyles.labelLg(color: Colors.white),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToneChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ToneChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppRadius.pill,
          onTap: () {
            AppHaptics.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.primaryContainer.withValues(alpha: 0.18)
                  : colors.surfaceContainerHigh,
              borderRadius: AppRadius.pill,
              border: Border.all(
                color: isSelected
                    ? colors.primaryContainer
                    : colors.cardBorder,
                width: isSelected ? 1.4 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? colors.primaryContainer : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: AppTextStyles.bodyXs(
                      color: isSelected ? colors.primaryContainer : colors.onSurface,
                    ).copyWith(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 10.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
