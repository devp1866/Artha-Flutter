import 'package:flutter/material.dart';

import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../models/account.dart';

/// Artha-styled payment account selector card that opens a sleek modal bottom
/// sheet instead of a plain stock `DropdownButtonFormField`.
class AccountPickerField extends StatelessWidget {
  final List<Account> accounts;
  final String? selectedAccountId;
  final ValueChanged<String?> onChanged;
  final String label;
  final String emptyLabel;
  final bool isLoading;
  final VoidCallback? onManageAccounts;

  const AccountPickerField({
    super.key,
    required this.accounts,
    required this.selectedAccountId,
    required this.onChanged,
    this.label = 'Paid via',
    this.emptyLabel = 'Not specified',
    this.isLoading = false,
    this.onManageAccounts,
  });

  Account? get _selectedAccount {
    if (selectedAccountId == null) return null;
    for (final a in accounts) {
      if (a.id == selectedAccountId) return a;
    }
    return null;
  }

  Future<void> _openSheet(BuildContext context) async {
    AppHaptics.selectionClick();
    final colors = context.appColors;
    final currentId = _selectedAccount?.id;

    final picked = await showModalBottomSheet<({bool changed, String? id})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final sheetColors = ctx.appColors;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: sheetColors.outlineVariant.withValues(alpha: 0.5),
                        borderRadius: AppRadius.pill,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Text(
                      label,
                      style: AppTextStyles.titleMd(color: sheetColors.onSurface),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        _AccountOptionTile(
                          icon: Icons.block_rounded,
                          iconColor: sheetColors.onSurfaceVariant,
                          title: emptyLabel,
                          subtitle: 'Leave unassigned',
                          selected: currentId == null,
                          onTap: () {
                            AppHaptics.selectionClick();
                            Navigator.pop(ctx, (changed: true, id: null));
                          },
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (accounts.isEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(
                              isLoading
                                  ? 'Loading your payment methods…'
                                  : 'No payment methods yet. Add Cash, UPI, Bank, or Card in Accounts.',
                              style: AppTextStyles.bodySm(
                                color: sheetColors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        for (final account in accounts) ...[
                          _AccountOptionTile(
                            icon: account.type.icon,
                            iconColor: sheetColors.primary,
                            title: account.name,
                            subtitle: account.isArchived
                                ? '${account.type.label} • Archived'
                                : account.type.label,
                            selected: currentId == account.id,
                            onTap: () {
                              AppHaptics.selectionClick();
                              Navigator.pop(
                                ctx,
                                (changed: true, id: account.id),
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                      ],
                    ),
                  ),
                  if (onManageAccounts != null) ...[
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.xs),
                    TextButton.icon(
                      onPressed: () {
                        AppHaptics.selectionClick();
                        Navigator.pop(ctx);
                        onManageAccounts!();
                      },
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: const Text('Manage Accounts & Payment Methods'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );

    if (picked != null && picked.changed) {
      onChanged(picked.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final selected = _selectedAccount;
    final accent = selected != null ? colors.primary : colors.onSurfaceVariant;

    return Material(
      color: colors.surfaceContainer,
      borderRadius: AppRadius.lgAll,
      child: InkWell(
        borderRadius: AppRadius.lgAll,
        onTap: () => _openSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 4,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgAll,
            border: Border.all(
              color: selected != null
                  ? colors.primaryContainer.withValues(alpha: 0.45)
                  : colors.cardBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected != null
                      ? colors.primaryContainer.withValues(alpha: 0.16)
                      : colors.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: AppRadius.smAll,
                ),
                child: Icon(
                  selected?.type.icon ?? Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: AppTextStyles.labelCaps(
                        color: colors.onSurfaceVariant,
                      ).copyWith(fontSize: 10),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (isLoading && accounts.isEmpty)
                          ? 'Loading payment methods…'
                          : (selected != null ? selected.name : emptyLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyLg(
                        color: selected != null
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ).copyWith(
                        fontWeight: selected != null
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.14),
                    borderRadius: AppRadius.pill,
                  ),
                  child: Text(
                    selected.type.label,
                    style: AppTextStyles.labelCaps(
                      color: colors.primary,
                    ).copyWith(fontSize: 10),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _AccountOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.16)
          : colors.surfaceContainer,
      borderRadius: AppRadius.mdAll,
      child: InkWell(
        borderRadius: AppRadius.mdAll,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdAll,
            border: Border.all(
              color: selected ? colors.primary : colors.cardBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: AppRadius.smAll,
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyLg(
                        color: colors.onSurface,
                      ).copyWith(
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTextStyles.bodySm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  color: colors.primary,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
