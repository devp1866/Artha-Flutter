import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/categories/app_categories.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/receipt_ocr_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';

class ReceiptScanReviewResult {
  final double amount;
  final String? note;
  final DateTime date;
  final String categoryId;

  const ReceiptScanReviewResult({
    required this.amount,
    this.note,
    required this.date,
    required this.categoryId,
  });
}

/// Presents Camera / Photo Library options with a clear privacy guarantee
/// and an offline caution warning when connectivity appears unavailable.
Future<ImageSource?> showReceiptSourceSheet(
  BuildContext context, {
  required bool isOnline,
}) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: context.appColors.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final colors = ctx.appColors;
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.document_scanner_rounded, color: colors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Scan Receipt (On-Device)',
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: isOnline
                      ? colors.primary.withValues(alpha: 0.08)
                      : Colors.amber.shade700.withValues(alpha: 0.12),
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(
                    color: isOnline
                        ? colors.primary.withValues(alpha: 0.25)
                        : Colors.amber.shade700.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isOnline
                          ? Icons.verified_user_outlined
                          : Icons.wifi_off_rounded,
                      size: 18,
                      color:
                          isOnline ? colors.primary : Colors.amber.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isOnline
                            ? 'Processed locally on your phone. Receipt photos are discarded immediately and never uploaded or stored.'
                            : 'Offline Caution: Standard receipts scan offline if your device has cached the scanner model. On a first-ever scan or if Google Play Services needs an initial download, you may need internet once—or you can enter details manually.',
                        style: AppTextStyles.bodyXs(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                tileColor: colors.surfaceContainer,
                leading: CircleAvatar(
                  backgroundColor: colors.primary.withValues(alpha: 0.14),
                  child: Icon(Icons.camera_alt_rounded, color: colors.primary),
                ),
                title: Text(
                  'Take Photo',
                  style: AppTextStyles.bodyLg(color: colors.onSurface),
                ),
                subtitle: Text(
                  'Capture a paper receipt cleanly',
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
                onTap: () {
                  AppHaptics.selectionClick();
                  Navigator.pop(ctx, ImageSource.camera);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                tileColor: colors.surfaceContainer,
                leading: CircleAvatar(
                  backgroundColor: colors.secondary.withValues(alpha: 0.14),
                  child: Icon(
                    Icons.photo_library_rounded,
                    color: colors.secondary,
                  ),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: AppTextStyles.bodyLg(color: colors.onSurface),
                ),
                subtitle: Text(
                  'Import a screenshot or saved bill image',
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
                onTap: () {
                  AppHaptics.selectionClick();
                  Navigator.pop(ctx, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Interactive review modal showing parsed receipt totals, alternative amounts,
/// subtotal/tax breakdown, merchant note, date, and category before applying.
Future<ReceiptScanReviewResult?> showReceiptScanReviewSheet(
  BuildContext context, {
  required ParsedReceiptData parsed,
  required List<AppCategory> categories,
  required String currencyCode,
  required String fallbackCategoryId,
}) {
  return showModalBottomSheet<ReceiptScanReviewResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.appColors.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _ReceiptReviewSheetBody(
      parsed: parsed,
      categories: categories,
      currencyCode: currencyCode,
      fallbackCategoryId: fallbackCategoryId,
    ),
  );
}

class _ReceiptReviewSheetBody extends StatefulWidget {
  final ParsedReceiptData parsed;
  final List<AppCategory> categories;
  final String currencyCode;
  final String fallbackCategoryId;

  const _ReceiptReviewSheetBody({
    required this.parsed,
    required this.categories,
    required this.currencyCode,
    required this.fallbackCategoryId,
  });

  @override
  State<_ReceiptReviewSheetBody> createState() =>
      _ReceiptReviewSheetBodyState();
}

class _ReceiptReviewSheetBodyState extends State<_ReceiptReviewSheetBody> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _date;
  late String _categoryId;
  bool _showRawText = false;

  @override
  void initState() {
    super.initState();
    final initialAmount = widget.parsed.totalAmount;
    _amountCtrl = TextEditingController(
      text: initialAmount == null
          ? ''
          : (initialAmount == initialAmount.roundToDouble()
              ? initialAmount.toInt().toString()
              : initialAmount.toStringAsFixed(2)),
    );
    _noteCtrl = TextEditingController(text: widget.parsed.merchantName ?? '');
    _date = widget.parsed.date ?? DateTime.now();

    String matchedCat = widget.fallbackCategoryId;
    final hint = widget.parsed.categoryHint;
    if (hint != null) {
      final hit = widget.categories.where((c) {
        return c.id.toLowerCase() == hint.toLowerCase() ||
            c.name.toLowerCase().contains(hint.toLowerCase());
      }).firstOrNull;
      if (hit != null) {
        matchedCat = hit.id;
      }
    }
    if (widget.categories.every((c) => c.id != matchedCat) &&
        widget.categories.isNotEmpty) {
      matchedCat = widget.categories.first.id;
    }
    _categoryId = matchedCat;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _selectCandidate(double val) {
    AppHaptics.selectionClick();
    setState(() {
      _amountCtrl.text = val == val.roundToDouble()
          ? val.toInt().toString()
          : val.toStringAsFixed(2);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  void _apply() {
    final val = double.tryParse(_amountCtrl.text.trim().replaceAll(',', ''));
    if (val == null || val <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter or select a valid amount.')),
      );
      return;
    }
    AppHaptics.mediumImpact();
    Navigator.pop(
      context,
      ReceiptScanReviewResult(
        amount: val,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        date: _date,
        categoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final symbol = getCurrencySymbol(widget.currencyCode);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final (confLabel, confColor) = switch (widget.parsed.confidence) {
      ReceiptScanConfidence.high => ('High Confidence', colors.primary),
      ReceiptScanConfidence.medium => ('Check Total', Colors.amber.shade700),
      ReceiptScanConfidence.low => ('Low Confidence — Verify', colors.error),
    };

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Review Scanned Receipt',
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: confColor.withValues(alpha: 0.14),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Text(
                      confLabel,
                      style: AppTextStyles.labelCaps(color: confColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              TextField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: AppTextStyles.headlineLg(color: colors.onSurface),
                decoration: InputDecoration(
                  labelText: 'Total Amount',
                  prefixText: '$symbol ',
                  filled: true,
                  fillColor: colors.surfaceContainer,
                ),
              ),

              if (widget.parsed.candidateAmounts.length > 1) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Detected amounts on receipt:',
                  style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: widget.parsed.candidateAmounts.map((amt) {
                    return ActionChip(
                      label: Text(formatCurrency(amt, widget.currencyCode)),
                      onPressed: () => _selectCandidate(amt),
                    );
                  }).toList(),
                ),
              ],

              if (widget.parsed.subtotalAmount != null ||
                  widget.parsed.taxAmount != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  [
                    if (widget.parsed.subtotalAmount != null)
                      'Subtotal ${formatCurrency(widget.parsed.subtotalAmount!, widget.currencyCode)}',
                    if (widget.parsed.taxAmount != null)
                      'Tax/GST ${formatCurrency(widget.parsed.taxAmount!, widget.currencyCode)}',
                  ].join('  •  '),
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
              ],

              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Merchant / Note',
                  filled: true,
                  fillColor: colors.surfaceContainer,
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _categoryId,
                      decoration: InputDecoration(
                        labelText: 'Category',
                        filled: true,
                        fillColor: colors.surfaceContainer,
                      ),
                      items: widget.categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(c.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _categoryId = v);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(DateFormat('MMM d').format(_date)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _showRawText = !_showRawText),
                  icon: Icon(
                    _showRawText
                        ? Icons.visibility_off_outlined
                        : Icons.text_snippet_outlined,
                    size: 16,
                  ),
                  label: Text(
                    _showRawText ? 'Hide OCR Text' : 'Inspect Raw OCR Text',
                  ),
                ),
              ),
              if (_showRawText)
                Container(
                  constraints: const BoxConstraints(maxHeight: 130),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.smAll,
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      widget.parsed.rawText,
                      style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),

              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Enter Manually'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _apply,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Apply to Expense'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
