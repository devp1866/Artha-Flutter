import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/services/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';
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

  void _showPersonOptions(BuildContext context, WidgetRef ref, double netBalance) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.edit_rounded, color: context.appColors.onSurface),
                title: Text('Edit Name', style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showEditNameDialog(context, ref);
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_rounded, color: netBalance == 0 ? context.appColors.error : context.appColors.outline),
                title: Text('Delete Person', style: AppTextStyles.bodyLg(color: netBalance == 0 ? context.appColors.error : context.appColors.outline)),
                subtitle: netBalance != 0 ? Text('Cannot delete while balance is unsettled', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)) : null,
                enabled: netBalance == 0,
                onTap: netBalance == 0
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
        title: const Text('Edit Name'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (val) => (val == null || val.trim().isEmpty) ? 'Required' : null,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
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
        final balance = ref.read(ledgerPeopleProvider).value?.firstWhere((p) => p.person.id == widget.personId);
        if (balance != null) {
          final updated = balance.person.copyWith(name: newName);
          await ref.read(ledgerRepositoryProvider).updatePerson(updated);
          ref.invalidate(ledgerPeopleProvider);
        }
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update name: $e')));
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final colors = context.appColors;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Person'),
        content: Text('Are you sure you want to delete ${widget.personName}? All their history will be permanently deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete', style: TextStyle(color: colors.error))),
        ],
      ),
    );
    if (confirm == true) {
      if (!context.mounted) return;
      try {
        await ref.read(ledgerRepositoryProvider).deletePerson(widget.personId);
        ref.invalidate(ledgerPeopleProvider);
        if (context.mounted) {
          context.pop(); // Go back
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(ledgerEntriesProvider(widget.personId));

    final positiveColor = colors.secondaryContainer; // teal — they owe me
    final negativeColor = colors.tertiaryContainer;  // violet — I owe them

    return Scaffold(
      backgroundColor: colors.background,
      // ── App Bar ─────────────────────────────────────────────────────────────
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: colors.onSurface, size: 20),
          tooltip: 'Back to Ledger',
          onPressed: () => context.pop(),
        ),
        title: Text('Personal Ledger',
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: colors.onSurface),
            tooltip: 'More options',
            onPressed: () {
              final entries = entriesAsync.value ?? [];
              double net = 0;
              for (final e in entries.where((e) => !e.isSettled)) {
                net += e.direction == LedgerDirection.owedToMe ? e.amount : -e.amount;
              }
              _showPersonOptions(context, ref, net);
            },
          ),
        ],
      ),

      // ── Body ────────────────────────────────────────────────────────────────
      body: entriesAsync.when(
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load entries.',
          onRetry: () => ref.invalidate(ledgerEntriesProvider(widget.personId)),
        ),
        data: (allEntries) {
          // Sort all entries newest-first for display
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

          // Net balance from active only
          double net = 0;
          for (final e in activeEntries) {
            net +=
                e.direction == LedgerDirection.owedToMe ? e.amount : -e.amount;
          }

          final hasUnsettled = activeEntries.isNotEmpty;
          final fmt = NumberFormat('#,##0.00');

          return Stack(
            children: [
              // ── Scrollable content ─────────────────────────────────────────
              SingleChildScrollView(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).padding.bottom + 120), // space for sticky bar
                child: Column(
                  children: [
                    // ── Hero header ──────────────────────────────────────────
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
                          // Avatar
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (net > 0 ? positiveColor : negativeColor)
                                  .withValues(alpha: 0.15),
                              border: Border.all(
                                color: net > 0 ? positiveColor : negativeColor,
                                width: 2.5,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                widget.personEmoji,
                                style: const TextStyle(fontSize: 40),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Name
                          Text(
                            widget.personName,
                            style: AppTextStyles.headlineLgMobile(
                                color: colors.onSurface),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),

                          // Direction label
                          Text(
                            net > 0
                                ? 'Owes you'
                                : net < 0
                                    ? 'You owe them'
                                    : 'All settled up',
                            style: AppTextStyles.bodySm(
                                color: colors.onSurfaceVariant),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Hero balance
                          Text(
                            net == 0
                                ? '₹0.00'
                                : '${net > 0 ? '+' : '-'}₹${fmt.format(net.abs())}',
                            style: AppTextStyles.displayLg(
                              color: net > 0
                                  ? positiveColor
                                  : net < 0
                                      ? negativeColor
                                      : colors.outline,
                            ),
                            textAlign: TextAlign.center,
                          ),

                          if (net != 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              net > 0 ? '(You are owed)' : '(You owe)',
                              style: AppTextStyles.bodySm(color: net > 0 ? positiveColor : negativeColor),
                            ),
                          ],

                          if (net == 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    color: positiveColor, size: 16),
                                const SizedBox(width: 4),
                                Text('Fully settled',
                                    style: AppTextStyles.bodySm(
                                        color: positiveColor)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    // ── Transaction History card ──────────────────────────────
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Section header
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
                                '${allEntries.length} entries',
                                style: AppTextStyles.bodySm(
                                    color: colors.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SizedBox(
                            height: 40,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (final f in const ['All', 'Gave', 'Received', 'Unsettled'])
                                  Padding(
                                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                                    child: FilterChip(
                                      label: Text(f),
                                      selected: _entryFilter == f,
                                      onSelected: (_) => setState(() => _entryFilter = f),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          if (sorted.isEmpty)
                            _EmptyHistory()
                          else
                            // Unified list card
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
                                  children: [
                                    ...List.generate(sorted.length, (i) {
                                      final entry = sorted[i];
                                      final isLast =
                                          i == sorted.length - 1;
                                      return Column(
                                        children: [
                                          Dismissible(
                                            key: ValueKey(entry.id),
                                            direction: DismissDirection.endToStart,
                                            background: Container(
                                              color: colors.errorContainer,
                                              alignment: Alignment.centerRight,
                                              padding: const EdgeInsets.only(right: 20),
                                              child: Icon(Icons.delete_outline,
                                                  color: colors.onErrorContainer),
                                            ),
                                            onDismissed: (_) => _deleteEntry(entry),
                                            child: _EntryRow(
                                              entry: entry,
                                              positiveColor: positiveColor,
                                              negativeColor: negativeColor,
                                              onTap: () => context.push(
                                                '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                                                extra: entry,
                                              ),
                                              onSettle: () => _toggleSettleEntry(entry),
                                              onDelete: () => _deleteEntry(entry),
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
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Sticky bottom action bar ─────────────────────────────────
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
                          // Add Entry (outline)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.push(
                                '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                              ),
                              icon: Icon(Icons.add_rounded,
                                  color: colors.onSurface, size: 20),
                              label: Text('Add Entry',
                                  style: AppTextStyles.bodyLg(
                                      color: colors.onSurface)),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md - 2),
                                side: BorderSide(color: colors.outline),
                                shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.lgAll),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),

                          // Settle Up (filled) — disabled if nothing to settle
                          Expanded(
                            child: FilledButton(
                              onPressed: hasUnsettled && !_isSettlingAll
                                  ? () => _showSettleSheet(activeEntries, net)
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: hasUnsettled
                                    ? colors.primaryContainer
                                    : colors.surfaceContainer,
                                disabledBackgroundColor:
                                    colors.surfaceContainerHigh,
                                padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md - 2),
                                shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.lgAll),
                              ),
                              child: _isSettlingAll
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color:
                                              colors.onPrimaryContainer))
                                  : Text(
                                      hasUnsettled
                                          ? 'Settle Up'
                                          : 'All Settled',
                                      style: AppTextStyles.bodyLg(
                                          color: hasUnsettled
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant),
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
      final repo = ref.read(ledgerRepositoryProvider);
      final newSettleStatus = !entry.isSettled;
      await repo.settleEntry(entry.id, isSettled: newSettleStatus);
      
      if (newSettleStatus) {
        await NotificationService().cancelLedgerReminders(entry.id);
      } else {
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
        AppHaptics.mediumImpact(); // Haptic for delete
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
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _showSettleSheet(
      List<LedgerEntry> active, double net) async {
    final colors = context.appColors;
    final absNet = net.abs();
    final ctrl = TextEditingController(text: absNet.toStringAsFixed(2));

    final result = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceContainerLow,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
            left: AppSpacing.md,
            right: AppSpacing.md,
            top: AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Settle Up', style: AppTextStyles.titleMd(color: colors.onSurface)),
              const SizedBox(height: AppSpacing.md),
              Text('Total unsettled balance is ₹${absNet.toStringAsFixed(2)}.', style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount to Settle',
                  prefixText: '₹ ',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => ctrl.clear(),
                  ),
                ),
                autofocus: true,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () {
                  final val = double.tryParse(ctrl.text.trim()) ?? 0;
                  if (val > 0 && val <= absNet) {
                    Navigator.pop(ctx, val);
                  } else {
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid amount up to the total balance.')));
                  }
                },
                child: const Text('Confirm Settlement'),
              ),
            ],
          ),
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
        
        if ((result - absNet).abs() < 0.01) {
          // Full settlement
          for (final entry in active) {
            await NotificationService().cancelLedgerReminders(entry.id);
          }
          await repo.settleAllForPerson(widget.personId);
          // Audit trail: a settled entry in the opposite direction for the total net amount
          await repo.insertEntry(LedgerEntry(
            id: '',
            userId: ref.read(supabaseClientProvider).auth.currentUser!.id,
            personId: widget.personId,
            amount: absNet,
            direction: net > 0 ? LedgerDirection.iOwe : LedgerDirection.owedToMe,
            date: DateTime.now(),
            note: 'Marked all settled',
            isSettled: true,
            createdAt: DateTime.now(),
          ));
        } else {
          // Partial settlement -> create offsetting entry
          final direction = net > 0 ? LedgerDirection.iOwe : LedgerDirection.owedToMe;
          final entry = LedgerEntry(
            id: '',
            userId: ref.read(supabaseClientProvider).auth.currentUser!.id,
            personId: widget.personId,
            amount: result,
            direction: direction,
            date: DateTime.now(),
            note: 'Partial Settlement',
            isSettled: false, // Remains active to offset the balance
            createdAt: DateTime.now(),
          );
          await repo.insertEntry(entry);
        }

        ref.invalidate(ledgerEntriesProvider(widget.personId));
        ref.invalidate(ledgerPeopleProvider);
        ref.invalidate(unsettledEntriesWithPersonProvider);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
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
// Entry Row — unified list item for Transaction History card
// Settled entries show strikethrough note and a ✓ Settled badge.
// ─────────────────────────────────────────────
class _EntryRow extends StatelessWidget {
  final LedgerEntry entry;
  final Color positiveColor;
  final Color negativeColor;
  final VoidCallback onSettle;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const _EntryRow({
    required this.entry,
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
    final directionColor =
        isSettled ? colors.outline : (isPositive ? positiveColor : negativeColor);
    final fmt = NumberFormat('#,##0.00');

    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.lg),
        color: colors.error.withValues(alpha: 0.15),
        child: Icon(Icons.delete_outline_rounded, color: colors.error),
      ),
      confirmDismiss: (_) async {
        onDelete();
        return false;
      },
      child: InkWell(
        onTap: onTap,
        onLongPress: onSettle, // long-press unsettled entry to settle it
        borderRadius: AppRadius.lgAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md, vertical: AppSpacing.sm + 4),
          child: Row(
            children: [
              // Direction icon in rounded square
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: directionColor.withValues(alpha: isSettled ? 0.08 : 0.16),
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(
                  isSettled
                      ? Icons.check_rounded
                      : isPositive
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                  color: directionColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
  
              // Note + date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (entry.note != null && entry.note!.isNotEmpty)
                      Text(
                        entry.note!,
                        style: AppTextStyles.bodyLg(
                          color: isSettled
                              ? colors.onSurfaceVariant
                              : colors.onSurface,
                        ).copyWith(
                          decoration: isSettled
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          decorationColor: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text(
                        isPositive ? 'Amount lent' : 'Amount borrowed',
                        style: AppTextStyles.bodyLg(
                          color: isSettled
                              ? colors.onSurfaceVariant
                              : colors.onSurface,
                        ).copyWith(
                          decoration: isSettled
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                      ),
                    Text(
                      DateFormat('dd MMM, yyyy').format(entry.date),
                      style:
                          AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
  
              // Amount + status badge
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isPositive ? '+' : '-'}₹${fmt.format(entry.amount)}',
                    style: AppTextStyles.dataMono(color: directionColor),
                  ),
                  const SizedBox(height: 4),
                    GestureDetector(
                      onTap: onSettle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isSettled ? colors.surfaceContainer : colors.surfaceContainerHighest,
                          borderRadius: AppRadius.pill,
                          border:
                              Border.all(color: colors.outlineVariant),
                        ),
                        child: Text(
                          isSettled ? 'Settled' : 'Unsettled',
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                        ),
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
            Icon(Icons.receipt_long_outlined,
                size: 48, color: colors.outline),
            const SizedBox(height: AppSpacing.md),
            Text('No entries yet',
                style: AppTextStyles.bodyLg(
                    color: colors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text('Tap "+ Add Entry" to record the first one.',
                style:
                    AppTextStyles.bodySm(color: colors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
