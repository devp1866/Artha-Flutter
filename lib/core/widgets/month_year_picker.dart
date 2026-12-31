import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/app_haptics.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'motion/smooth_state_switcher.dart';

Future<DateTime?> showMonthYearPicker(BuildContext context, DateTime initialDate) {
  return showDialog<DateTime>(
    context: context,
    builder: (context) {
      return _MonthYearPickerDialog(initialDate: initialDate);
    },
  );
}

class _MonthYearPickerDialog extends StatefulWidget {
  final DateTime initialDate;

  const _MonthYearPickerDialog({required this.initialDate});

  @override
  State<_MonthYearPickerDialog> createState() => _MonthYearPickerDialogState();
}

class _MonthYearPickerDialogState extends State<_MonthYearPickerDialog> {
  late int _selectedYear;
  late int _selectedMonth;

  @override
  void initState() {
    super.initState();
    _selectedYear = widget.initialDate.year;
    _selectedMonth = widget.initialDate.month;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.appColors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header: Year selector
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Previous year',
                  icon: Icon(Icons.chevron_left, color: context.appColors.onSurfaceVariant),
                  onPressed: () {
                    AppHaptics.selectionClick();
                    setState(() => _selectedYear--);
                  },
                ),
                SmoothStateSwitcher(
                  duration: AppMotion.fast,
                  child: Text(
                    _selectedYear.toString(),
                    key: ValueKey(_selectedYear),
                    style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                  ),
                ),
                IconButton(
                  tooltip: 'Next year',
                  icon: Icon(Icons.chevron_right, color: context.appColors.onSurfaceVariant),
                  onPressed: _selectedYear < DateTime.now().year
                      ? () {
                          AppHaptics.selectionClick();
                          setState(() => _selectedYear++);
                        }
                      : null, // Disable next year if it's the current year (or future)
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            
            // Months grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 1.5,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: 12,
              itemBuilder: (context, index) {
                final monthNum = index + 1;
                final isSelected = _selectedMonth == monthNum;
                final isFuture = _selectedYear == DateTime.now().year && monthNum > DateTime.now().month;
                
                return InkWell(
                  onTap: isFuture
                      ? null
                      : () {
                          AppHaptics.selectionClick();
                          setState(() {
                            _selectedMonth = monthNum;
                          });
                          Navigator.of(context).pop(DateTime(_selectedYear, _selectedMonth));
                        },
                  borderRadius: AppRadius.smAll,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected ? context.appColors.primaryContainer : Colors.transparent,
                      borderRadius: AppRadius.smAll,
                      border: Border.all(
                        color: isSelected 
                            ? context.appColors.primaryContainer 
                            : context.appColors.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      DateFormat('MMM').format(DateTime(2000, monthNum)),
                      style: AppTextStyles.bodyLg(
                        color: isFuture 
                            ? context.appColors.onSurfaceVariant.withValues(alpha: 0.3)
                            : isSelected 
                                ? context.appColors.onPrimaryContainer 
                                : context.appColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Cancel', style: AppTextStyles.labelCaps(color: context.appColors.primary)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
