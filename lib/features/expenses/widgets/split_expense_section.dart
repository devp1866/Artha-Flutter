import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../ledger/models/ledger_person.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../models/expense_split.dart';

class SplitExpenseSection extends ConsumerStatefulWidget {
  final Money totalBill;
  final ExpenseSplitData splitData;
  final ValueChanged<ExpenseSplitData> onSplitChanged;

  const SplitExpenseSection({
    super.key,
    required this.totalBill,
    required this.splitData,
    required this.onSplitChanged,
  });

  @override
  ConsumerState<SplitExpenseSection> createState() => _SplitExpenseSectionState();
}

class _SplitExpenseSectionState extends ConsumerState<SplitExpenseSection> {
  final Map<String, TextEditingController> _customControllers = {};

  @override
  void didUpdateWidget(covariant SplitExpenseSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.totalBill != widget.totalBill && widget.splitData.isSplitEnabled) {
      if (widget.splitData.isEquallySplit) {
        final updated = ExpenseSplitData.computeEqualSplit(
          isSplitEnabled: true,
          totalBill: widget.totalBill,
          participants: widget.splitData.participants,
        );
        widget.onSplitChanged(updated);
      } else {
        final updated = ExpenseSplitData.computeCustomSplit(
          isSplitEnabled: true,
          totalBill: widget.totalBill,
          participants: widget.splitData.participants,
        );
        widget.onSplitChanged(updated);
      }
    }
  }

  @override
  void dispose() {
    for (final ctrl in _customControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  TextEditingController _getControllerForPerson(String personId, Money amount) {
    if (!_customControllers.containsKey(personId)) {
      _customControllers[personId] = TextEditingController(
        text: amount.isPositive ? amount.toDecimalString() : '',
      );
    }
    return _customControllers[personId]!;
  }

  void _onToggleSplit(bool enabled) {
    AppHaptics.selectionClick();
    if (!enabled) {
      widget.onSplitChanged(widget.splitData.copyWith(isSplitEnabled: false));
    } else {
      final updated = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: true,
        totalBill: widget.totalBill,
        participants: widget.splitData.participants,
      );
      widget.onSplitChanged(updated);
    }
  }

  void _toggleParticipant(LedgerPerson person) {
    AppHaptics.lightImpact();
    final current = List<SplitParticipant>.from(widget.splitData.participants);
    final existingIdx = current.indexWhere((p) => p.personId == person.id);

    if (existingIdx >= 0) {
      current.removeAt(existingIdx);
      _customControllers.remove(person.id)?.dispose();
    } else {
      current.add(SplitParticipant(
        personId: person.id,
        personName: person.name,
        amount: Money.zero,
      ));
    }

    if (widget.splitData.isEquallySplit) {
      final updated = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: widget.splitData.isSplitEnabled,
        totalBill: widget.totalBill,
        participants: current,
      );
      widget.onSplitChanged(updated);
    } else {
      final updated = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: widget.splitData.isSplitEnabled,
        totalBill: widget.totalBill,
        participants: current,
      );
      widget.onSplitChanged(updated);
    }
  }

  void _onModeChanged(bool equallySplit) {
    AppHaptics.selectionClick();
    if (equallySplit) {
      final updated = ExpenseSplitData.computeEqualSplit(
        isSplitEnabled: widget.splitData.isSplitEnabled,
        totalBill: widget.totalBill,
        participants: widget.splitData.participants,
      );
      widget.onSplitChanged(updated);
    } else {
      // Sync text controllers
      for (final p in widget.splitData.participants) {
        final ctrl = _getControllerForPerson(p.personId, p.amount);
        ctrl.text = p.amount.isPositive ? p.amount.toDecimalString() : '';
      }
      final updated = ExpenseSplitData.computeCustomSplit(
        isSplitEnabled: widget.splitData.isSplitEnabled,
        totalBill: widget.totalBill,
        participants: widget.splitData.participants,
      );
      widget.onSplitChanged(updated);
    }
  }

  void _onCustomAmountChanged(String personId, String text) {
    final parsed = Money.tryParse(text) ?? Money.zero;
    final current = widget.splitData.participants.map((p) {
      if (p.personId == personId) {
        return p.copyWith(amount: parsed);
      }
      return p;
    }).toList();

    final updated = ExpenseSplitData.computeCustomSplit(
      isSplitEnabled: widget.splitData.isSplitEnabled,
      totalBill: widget.totalBill,
      participants: current,
    );
    widget.onSplitChanged(updated);
  }

  Future<void> _showAddFriendDialog() async {
    final nameCtrl = TextEditingController();
    final person = await showDialog<LedgerPerson>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.appColors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
        title: Text(
          'Add Friend to Ledger',
          style: AppTextStyles.titleMd(color: ctx.appColors.onSurface),
        ),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          style: AppTextStyles.bodyLg(color: ctx.appColors.onSurface),
          decoration: InputDecoration(
            hintText: "Friend's full or nick name",
            hintStyle: AppTextStyles.bodyLg(
              color: ctx.appColors.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: Text(
              'Cancel',
              style: AppTextStyles.labelCaps(color: ctx.appColors.onSurfaceVariant),
            ),
          ),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isNotEmpty) {
                final userId = ref.read(supabaseClientProvider).auth.currentUser?.id ?? '';
                final newPerson = LedgerPerson(
                  id: '',
                  userId: userId,
                  name: name,
                  createdAt: DateTime.now(),
                );
                Navigator.of(ctx).pop(newPerson);
              }
            },
            child: Text(
              'Add',
              style: AppTextStyles.labelCaps(color: ctx.appColors.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );

    if (person != null && mounted) {
      final repo = ref.read(ledgerRepositoryProvider);
      final created = await repo.insertPerson(person);
      ref.invalidate(ledgerPeopleProvider);
      _toggleParticipant(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencyProvider);
    final peopleAsync = ref.watch(ledgerPeopleProvider);
    final isEnabled = widget.splitData.isSplitEnabled;
    final participants = widget.splitData.participants;
    final totalBill = widget.totalBill;
    final myShare = widget.splitData.myShare;
    final friendsTotal = widget.splitData.friendsTotal;

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(
          color: isEnabled
              ? context.appColors.primary.withValues(alpha: 0.3)
              : context.appColors.cardBorder,
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isEnabled
                      ? context.appColors.primaryContainer
                      : context.appColors.surfaceContainerLowest,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(
                  Icons.call_split_rounded,
                  size: 20,
                  color: isEnabled
                      ? context.appColors.onPrimaryContainer
                      : context.appColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Split with Friends',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                    ),
                    Text(
                      'Log personal net share & debts into Ledger',
                      style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isEnabled,
                onChanged: _onToggleSplit,
                activeTrackColor: context.appColors.primary,
              ),
            ],
          ),

          if (isEnabled) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.md),

            // Friends Selection
            Text(
              'Select Friends to Split With',
              style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xs),

            peopleAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (err, _) => Text(
                'Failed to load friends: $err',
                style: AppTextStyles.bodySm(color: context.appColors.error),
              ),
              data: (peopleBalances) {
                final people = peopleBalances.map((pb) => pb.person).toList();

                return Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    ...people.map((p) {
                      final isSelected =
                          participants.any((part) => part.personId == p.id);
                      return FilterChip(
                        avatar: CircleAvatar(
                          radius: 12,
                          backgroundColor: isSelected
                              ? context.appColors.onPrimaryContainer.withValues(alpha: 0.2)
                              : context.appColors.surfaceContainerHigh,
                          child: Text(
                            p.avatarInitials,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? context.appColors.onPrimaryContainer
                                  : context.appColors.onSurface,
                            ),
                          ),
                        ),
                        label: Text(p.name),
                        selected: isSelected,
                        onSelected: (_) => _toggleParticipant(p),
                        selectedColor: context.appColors.primaryContainer,
                        labelStyle: AppTextStyles.bodySm(
                          color: isSelected
                              ? context.appColors.onPrimaryContainer
                              : context.appColors.onSurface,
                        ).copyWith(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.pill,
                          side: BorderSide(
                            color: isSelected
                                ? context.appColors.primary
                                : context.appColors.outlineVariant,
                          ),
                        ),
                      );
                    }),
                    ActionChip(
                      avatar: Icon(
                        Icons.person_add_rounded,
                        size: 16,
                        color: context.appColors.primary,
                      ),
                      label: const Text('Add Friend'),
                      onPressed: _showAddFriendDialog,
                      backgroundColor: context.appColors.surfaceContainerLowest,
                      labelStyle: AppTextStyles.bodySm(color: context.appColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.pill,
                        side: BorderSide(color: context.appColors.primary.withValues(alpha: 0.4)),
                      ),
                    ),
                  ],
                );
              },
            ),

            if (participants.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),

              // Split Mode Selector: Equal vs Custom
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: widget.splitData.isEquallySplit
                            ? context.appColors.primaryContainer.withValues(alpha: 0.3)
                            : Colors.transparent,
                        side: BorderSide(
                          color: widget.splitData.isEquallySplit
                              ? context.appColors.primary
                              : context.appColors.outlineVariant,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                      ),
                      onPressed: () => _onModeChanged(true),
                      child: Text(
                        'Split Equally',
                        style: TextStyle(
                          color: widget.splitData.isEquallySplit
                              ? context.appColors.primary
                              : context.appColors.onSurfaceVariant,
                          fontWeight: widget.splitData.isEquallySplit
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: !widget.splitData.isEquallySplit
                            ? context.appColors.primaryContainer.withValues(alpha: 0.3)
                            : Colors.transparent,
                        side: BorderSide(
                          color: !widget.splitData.isEquallySplit
                              ? context.appColors.primary
                              : context.appColors.outlineVariant,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                      ),
                      onPressed: () => _onModeChanged(false),
                      child: Text(
                        'Custom Amounts',
                        style: TextStyle(
                          color: !widget.splitData.isEquallySplit
                              ? context.appColors.primary
                              : context.appColors.onSurfaceVariant,
                          fontWeight: !widget.splitData.isEquallySplit
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.sm),

              // Mode Details
              if (widget.splitData.isEquallySplit) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(
                      color: context.appColors.cardBorder.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: context.appColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.group_rounded,
                          size: 16,
                          color: context.appColors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1 (You) + ${participants.length} Friends = ${participants.length + 1} People',
                              style: AppTextStyles.bodySm(color: context.appColors.onSurface)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatCurrency((totalBill.isPositive ? totalBill.divideByInt(participants.length + 1) : Money.zero), currency)} per person',
                              style: AppTextStyles.labelCaps(color: context.appColors.primary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // Custom Amount Rows
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: participants.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
                  itemBuilder: (context, idx) {
                    final part = participants[idx];
                    final ctrl = _getControllerForPerson(part.personId, part.amount);

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: context.appColors.surfaceContainerLowest,
                        borderRadius: AppRadius.mdAll,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              part.personName,
                              style: AppTextStyles.bodyLg(color: context.appColors.onSurface),
                            ),
                          ),
                          Text(
                            currency,
                            style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: ctrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                              ],
                              textAlign: TextAlign.end,
                              style: AppTextStyles.bodyLg(
                                color: context.appColors.onSurface,
                              ).copyWith(fontWeight: FontWeight.bold),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs,
                                  vertical: AppSpacing.xs,
                                ),
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (val) => _onCustomAmountChanged(part.personId, val),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              const SizedBox(height: AppSpacing.md),

              // Live Breakdown Summary
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLowest,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(
                    color: friendsTotal > totalBill
                        ? context.appColors.error
                        : context.appColors.cardBorder,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Bill',
                          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                        ),
                        Text(
                          formatCurrency(totalBill, currency),
                          style: AppTextStyles.bodySm(
                            color: context.appColors.onSurface,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Owed by Friends (Ledger)',
                          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                        ),
                        Text(
                          '+${formatCurrency(friendsTotal, currency)}',
                          style: AppTextStyles.bodySm(
                            color: context.appColors.secondary,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: Divider(height: 1),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Your Net Expense',
                          style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                        ),
                        Text(
                          formatCurrency(myShare.isNegative ? Money.zero : myShare, currency),
                          style: AppTextStyles.titleMd(
                            color: friendsTotal > totalBill
                                ? context.appColors.error
                                : context.appColors.primary,
                          ).copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    if (friendsTotal > totalBill) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Friends total exceeds bill amount! Please adjust amounts.',
                        style: AppTextStyles.bodySm(color: context.appColors.error),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
