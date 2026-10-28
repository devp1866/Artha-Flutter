import 'package:flutter/material.dart';

import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_decimal.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/math_evaluator.dart';

/// Interactive modal calculator sheet for financial amounts.
class FintechCalculatorSheet extends StatefulWidget {
  final String initialValue;
  final String currencyCode;
  final ValueChanged<double> onApply;

  const FintechCalculatorSheet({
    super.key,
    required this.initialValue,
    required this.currencyCode,
    required this.onApply,
  });

  static Future<void> show({
    required BuildContext context,
    required String initialValue,
    required String currencyCode,
    required ValueChanged<double> onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FintechCalculatorSheet(
        initialValue: initialValue,
        currencyCode: currencyCode,
        onApply: onApply,
      ),
    );
  }

  @override
  State<FintechCalculatorSheet> createState() => _FintechCalculatorSheetState();
}

class _FintechCalculatorSheetState extends State<FintechCalculatorSheet> {
  late String _expression;
  double? _evaluatedResult;

  @override
  void initState() {
    super.initState();
    final init = widget.initialValue.trim().replaceAll(',', '');
    final parsed = double.tryParse(init);
    _expression = (parsed != null && parsed > 0)
        ? (parsed == parsed.roundToDouble()
            ? parsed.toInt().toString()
            : parsed.toString())
        : '';
    _evaluate();
  }

  void _evaluate() {
    if (_expression.isEmpty) {
      _evaluatedResult = 0.0;
    } else {
      _evaluatedResult = MathEvaluator.evaluate(_expression);
    }
  }

  void _onKeyPress(String key) {
    AppHaptics.lightImpact();
    setState(() {
      if (key == 'C') {
        _expression = '';
      } else if (key == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
      } else if (key == '=') {
        AppHaptics.mediumImpact();
        if (_evaluatedResult != null && _evaluatedResult! > 0) {
          _expression = _evaluatedResult == _evaluatedResult!.roundToDouble()
              ? _evaluatedResult!.toInt().toString()
              : _evaluatedResult!.toStringAsFixed(2);
        }
      } else if (key == '+' || key == '-' || key == '×' || key == '÷') {
        if (_expression.isEmpty) {
          if (key == '-') _expression += key;
        } else {
          final lastChar = _expression[_expression.length - 1];
          if ('+-×÷'.contains(lastChar)) {
            _expression =
                _expression.substring(0, _expression.length - 1) + key;
          } else {
            _expression += ' $key ';
          }
        }
      } else if (key == '.') {
        // Only allow dot if current token does not already have a dot
        final parts = _expression.split(' ');
        final currentPart = parts.isNotEmpty ? parts.last : '';
        if (!currentPart.contains('.')) {
          _expression += currentPart.isEmpty ? '0.' : '.';
        }
      } else {
        // Digits
        _expression += key;
      }

      _evaluate();
    });
  }

  void _applyPercentage(double percent) {
    AppHaptics.mediumImpact();
    setState(() {
      final base = MathEvaluator.evaluateDecimal(_expression);
      if (base != null && !base.isZero && !base.isNegative) {
        final percentDec = CurrencyDecimal.fromDouble(percent) / CurrencyDecimal.parse('100');
        final total = base + (base * percentDec);
        final formatted = total.toStringAsFixed(2);
        _expression = formatted.endsWith('.00') ? formatted.substring(0, formatted.length - 3) : formatted;
        _evaluate();
      }
    });
  }

  void _confirm() {
    AppHaptics.mediumImpact();
    final result = _evaluatedResult ?? MathEvaluator.evaluate(_expression) ?? 0.0;
    widget.onApply(result);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final displayResult = _evaluatedResult != null
        ? formatCurrency(_evaluatedResult!, widget.currencyCode)
        : 'Invalid';

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: colors.cardBorder),
          left: BorderSide(color: colors.cardBorder),
          right: BorderSide(color: colors.cardBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grab handle
              Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant.withValues(alpha: 0.4),
                    borderRadius: AppRadius.pill,
                  ),
                ),
              ),

              // Title and close
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.calculate_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Financial Calculator',
                        style: AppTextStyles.titleMd(color: colors.onSurface),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: colors.onSurfaceVariant,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),

              // Expression & Result Screen
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(
                    color: colors.cardBorder.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Formula
                    Text(
                      _expression.isEmpty ? '0' : _expression,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Result preview
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '= ',
                          style: AppTextStyles.headlineLg(
                            color: colors.primaryContainer,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            displayResult,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.headlineLg(
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xs),

              // Quick Tip / Tax percentage chips
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _PercentageChip(
                    label: '+5% Tip',
                    onTap: () => _applyPercentage(5),
                  ),
                  _PercentageChip(
                    label: '+10% Tip',
                    onTap: () => _applyPercentage(10),
                  ),
                  _PercentageChip(
                    label: '+18% GST',
                    onTap: () => _applyPercentage(18),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.sm),

              // Keypad grid
              _buildKeypadRow(['C', '⌫', '%', '÷'], isTopRow: true),
              const SizedBox(height: 8),
              _buildKeypadRow(['7', '8', '9', '×']),
              const SizedBox(height: 8),
              _buildKeypadRow(['4', '5', '6', '-']),
              const SizedBox(height: 8),
              _buildKeypadRow(['1', '2', '3', '+']),
              const SizedBox(height: 8),
              _buildKeypadRow(['0', '.', '=', 'confirm'], isBottomRow: true),

              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys,
      {bool isTopRow = false, bool isBottomRow = false}) {
    return Row(
      children: keys.map((key) {
        if (key == 'confirm') {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilledButton(
                onPressed: _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: context.appColors.primary,
                  foregroundColor: context.appColors.onPrimaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.mdAll,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Icon(Icons.check_rounded, size: 24),
              ),
            ),
          );
        }

        final isOperator = ['+', '-', '×', '÷', '='].contains(key);
        final isAction = ['C', '⌫', '%'].contains(key);

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: _KeypadButton(
              label: key,
              isOperator: isOperator,
              isAction: isAction,
              onTap: () {
                if (key == '%') {
                  _applyPercentage(10);
                } else {
                  _onKeyPress(key);
                }
              },
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  final String label;
  final bool isOperator;
  final bool isAction;
  final VoidCallback onTap;

  const _KeypadButton({
    required this.label,
    this.isOperator = false,
    this.isAction = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Color bg;
    Color fg;

    if (isOperator) {
      bg = colors.primaryContainer.withValues(alpha: 0.18);
      fg = colors.primaryContainer;
    } else if (isAction) {
      bg = colors.surfaceContainerHighest;
      fg = colors.error;
    } else {
      bg = colors.surfaceContainerHigh;
      fg = colors.onSurface;
    }

    return Material(
      color: bg,
      borderRadius: AppRadius.mdAll,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdAll,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdAll,
            border: Border.all(
              color: colors.cardBorder.withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 18,
              fontWeight: isOperator || isAction ? FontWeight.w700 : FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _PercentageChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PercentageChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return ActionChip(
      label: Text(label),
      labelStyle: AppTextStyles.labelCaps(
        color: colors.primaryContainer,
      ),
      backgroundColor: colors.primaryContainer.withValues(alpha: 0.08),
      side: BorderSide(
        color: colors.primaryContainer.withValues(alpha: 0.25),
      ),
      shape: const StadiumBorder(),
      onPressed: onTap,
    );
  }
}
