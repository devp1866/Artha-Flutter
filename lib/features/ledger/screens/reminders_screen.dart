import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/widget_sync_helper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion/animated_money_text.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';
import '../providers/split_reimbursement_provider.dart';
import '../widgets/monogram_avatar.dart';
import 'widgets/whatsapp_reminder_sheet.dart';

enum ReminderDirectionFilter { all, toCollect, toPay }

enum ReminderUrgencyFilter { all, urgent, moderate, recent }

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  ReminderDirectionFilter _directionFilter = ReminderDirectionFilter.all;
  ReminderUrgencyFilter _urgencyFilter = ReminderUrgencyFilter.all;
  String? _settlingEntryId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openWhatsAppReminderFor(
    UnsettledEntryInfo info,
    List<UnsettledEntryInfo> allEntries,
    String currencyCode,
  ) async {
    AppHaptics.lightImpact();
    final prefs = ref.read(sharedPreferencesProvider);
    final key = 'ledger_phone_${info.person.id}';
    final storedPhone = prefs.getString(key);

    final personEntries = allEntries
        .where((e) => e.person.id == info.person.id)
        .map((e) => e.entry)
        .toList();
    Money net = Money.zero;
    for (final e in personEntries) {
      net += e.direction == LedgerDirection.owedToMe ? e.amount : -e.amount;
    }

    await WhatsAppReminderSheet.show(
      context: context,
      personName: info.person.name,
      phone: storedPhone,
      netBalance: net.isPositive ? net : info.entry.amount,
      unsettledEntries: personEntries.isNotEmpty ? personEntries : [info.entry],
      currencyCode: currencyCode,
      onPhoneSaved: (phone) async {
        await prefs.setString(key, phone.trim());
      },
    );
  }

  Future<void> _quickSettleEntry(
    UnsettledEntryInfo info,
    String currencyCode,
  ) async {
    if (_settlingEntryId != null) return;
    final isCollectible = info.entry.direction == LedgerDirection.owedToMe;
    final amountText = formatCurrency(info.entry.amount, currencyCode);

    bool recordReimbursement = isCollectible;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: ctx.appColors.surfaceContainerHigh,
          title: Text(isCollectible ? 'Mark as Collected?' : 'Mark as Paid?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isCollectible
                    ? 'Confirm receiving $amountText from ${info.person.name}?'
                    : 'Confirm paying $amountText to ${info.person.name}?',
                style: AppTextStyles.bodyMd(color: ctx.appColors.onSurfaceVariant),
              ),
              if (isCollectible) ...[
                const SizedBox(height: AppSpacing.sm),
                CheckboxListTile(
                  value: recordReimbursement,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Count as split reimbursement in Insights',
                    style: AppTextStyles.bodySm(color: ctx.appColors.onSurface),
                  ),
                  onChanged: (v) =>
                      setDialogState(() => recordReimbursement = v ?? true),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _settlingEntryId = info.entry.id);
    try {
      AppHaptics.mediumImpact();
      await ref
          .read(ledgerRepositoryProvider)
          .settleEntry(info.entry.id, isSettled: true);
      await NotificationService().cancelLedgerReminders(info.entry.id);
      if (isCollectible && recordReimbursement) {
        await ref
            .read(splitReimbursementProvider.notifier)
            .recordReimbursement(
              entryId: info.entry.id,
              personName: info.person.name,
              amount: info.entry.amount,
            );
      }
      ref.invalidate(unsettledEntriesWithPersonProvider);
      ref.invalidate(ledgerPeopleProvider);
      ref.invalidate(ledgerEntriesProvider(info.person.id));
      unawaited(refreshWidgetsFromRepo(ref));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Marked $amountText with ${info.person.name} settled'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not settle entry: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _settlingEntryId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(unsettledEntriesWithPersonProvider);
    final currencyCode = ref.watch(currencyProvider);
    final isMasked = ref.watch(privacyModeProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: colors.onSurface, size: 20),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.ledger);
            }
          },
        ),
        title: Text(
          'Payment Reminders',
          style: AppTextStyles.titleMd(color: colors.onSurface),
        ),
        actions: [
          IconButton(
            tooltip: 'Notification preferences',
            icon: Icon(Icons.tune_rounded, color: colors.onSurfaceVariant),
            onPressed: () {
              AppHaptics.selectionClick();
              context.push(AppRoutes.notificationSettings);
            },
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: entriesAsync.when(
        loading: () => const ListShimmer(count: 5, itemHeight: 120),
        error: (e, _) => AppErrorView(
          message: 'Unable to load reminders.',
          onRetry: () => ref.invalidate(unsettledEntriesWithPersonProvider),
        ),
        data: (allEntries) {
          if (allEntries.isEmpty) {
            return const _AllSettledEmptyView();
          }

          Money totalToCollect = Money.zero;
          Money totalToPay = Money.zero;
          int collectCount = 0;
          int payCount = 0;

          for (final info in allEntries) {
            if (info.entry.direction == LedgerDirection.owedToMe) {
              totalToCollect += info.entry.amount;
              collectCount++;
            } else {
              totalToPay += info.entry.amount;
              payCount++;
            }
          }

          final netBalance = totalToCollect - totalToPay;

          final filtered = allEntries.where((info) {
            if (_directionFilter == ReminderDirectionFilter.toCollect &&
                info.entry.direction != LedgerDirection.owedToMe) {
              return false;
            }
            if (_directionFilter == ReminderDirectionFilter.toPay &&
                info.entry.direction != LedgerDirection.iOwe) {
              return false;
            }

            if (_urgencyFilter == ReminderUrgencyFilter.urgent &&
                info.daysOverdue < 90) {
              return false;
            }
            if (_urgencyFilter == ReminderUrgencyFilter.moderate &&
                (info.daysOverdue < 30 || info.daysOverdue >= 90)) {
              return false;
            }
            if (_urgencyFilter == ReminderUrgencyFilter.recent &&
                info.daysOverdue >= 30) {
              return false;
            }

            if (_searchQuery.isNotEmpty) {
              final q = _searchQuery.toLowerCase();
              final matchesPerson = info.person.name.toLowerCase().contains(q);
              final matchesNote =
                  (info.entry.note ?? '').toLowerCase().contains(q);
              if (!matchesPerson && !matchesNote) {
                return false;
              }
            }

            return true;
          }).toList()
            ..sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));

          final hasActiveFilter =
              _directionFilter != ReminderDirectionFilter.all ||
                  _urgencyFilter != ReminderUrgencyFilter.all ||
                  _searchQuery.isNotEmpty;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(unsettledEntriesWithPersonProvider);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, 100,
              ),
              children: [
                // ── Hero Position Summary Card ──────────────────────────────
                _RemindersHeroSummary(
                  totalToCollect: totalToCollect,
                  totalToPay: totalToPay,
                  collectCount: collectCount,
                  payCount: payCount,
                  netBalance: netBalance,
                  currencyCode: currencyCode,
                  isMasked: isMasked,
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Search Bar ─────────────────────────────────────────────
                TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  style: AppTextStyles.bodyMd(color: colors.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Search by person or note...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: colors.surfaceContainerLow,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.pill,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.pill,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // ── Segmented Direction Switcher ────────────────────────────
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: AppRadius.pill,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      _SegmentTab(
                        label: 'All (${allEntries.length})',
                        selected:
                            _directionFilter == ReminderDirectionFilter.all,
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() =>
                              _directionFilter = ReminderDirectionFilter.all);
                        },
                      ),
                      _SegmentTab(
                        label: 'Collect ($collectCount)',
                        selected: _directionFilter ==
                            ReminderDirectionFilter.toCollect,
                        accentColor: colors.secondaryContainer,
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() => _directionFilter =
                              ReminderDirectionFilter.toCollect);
                        },
                      ),
                      _SegmentTab(
                        label: 'Pay ($payCount)',
                        selected:
                            _directionFilter == ReminderDirectionFilter.toPay,
                        accentColor: colors.error,
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() =>
                              _directionFilter = ReminderDirectionFilter.toPay);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs + 2),

                // ── Urgency Filter Strip ───────────────────────────────────
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _UrgencyChip(
                        label: 'All Ages',
                        selected: _urgencyFilter == ReminderUrgencyFilter.all,
                        onSelected: () {
                          AppHaptics.selectionClick();
                          setState(
                              () => _urgencyFilter = ReminderUrgencyFilter.all);
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _UrgencyChip(
                        label: '90d+ Critical',
                        selected:
                            _urgencyFilter == ReminderUrgencyFilter.urgent,
                        accentColor: colors.error,
                        onSelected: () {
                          AppHaptics.selectionClick();
                          setState(() =>
                              _urgencyFilter = ReminderUrgencyFilter.urgent);
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _UrgencyChip(
                        label: '30–89d Pending',
                        selected:
                            _urgencyFilter == ReminderUrgencyFilter.moderate,
                        accentColor: Colors.amber,
                        onSelected: () {
                          AppHaptics.selectionClick();
                          setState(() =>
                              _urgencyFilter = ReminderUrgencyFilter.moderate);
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _UrgencyChip(
                        label: '<30d Recent',
                        selected:
                            _urgencyFilter == ReminderUrgencyFilter.recent,
                        accentColor: colors.secondaryContainer,
                        onSelected: () {
                          AppHaptics.selectionClick();
                          setState(() =>
                              _urgencyFilter = ReminderUrgencyFilter.recent);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                if (hasActiveFilter)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Row(
                      children: [
                        Icon(Icons.filter_list_rounded,
                            size: 14, color: colors.primary),
                        const SizedBox(width: 4),
                        Text(
                          '${filtered.length} of ${allEntries.length} pending',
                          style: AppTextStyles.bodySm(color: colors.primary),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            AppHaptics.selectionClick();
                            setState(() {
                              _directionFilter = ReminderDirectionFilter.all;
                              _urgencyFilter = ReminderUrgencyFilter.all;
                              _searchQuery = '';
                              _searchCtrl.clear();
                            });
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                  ),

                if (filtered.isEmpty)
                  _FilteredEmptyView(
                    onReset: () {
                      AppHaptics.selectionClick();
                      setState(() {
                        _directionFilter = ReminderDirectionFilter.all;
                        _urgencyFilter = ReminderUrgencyFilter.all;
                        _searchQuery = '';
                        _searchCtrl.clear();
                      });
                    },
                  )
                else
                  ...filtered.map(
                    (info) => _ReminderCard(
                      info: info,
                      currencyCode: currencyCode,
                      isMasked: isMasked,
                      isSettling: _settlingEntryId == info.entry.id,
                      onOpenPerson: () {
                        AppHaptics.selectionClick();
                        context.push(AppRoutes.ledgerPersonDetail,
                            extra: info.person);
                      },
                      onRemind: () => _openWhatsAppReminderFor(
                        info,
                        allEntries,
                        currencyCode,
                      ),
                      onSettle: () => _quickSettleEntry(info, currencyCode),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// =============================================================================
// Hero Summary Card
// =============================================================================

class _RemindersHeroSummary extends StatelessWidget {
  final Money totalToCollect;
  final Money totalToPay;
  final int collectCount;
  final int payCount;
  final Money netBalance;
  final String currencyCode;
  final bool isMasked;

  const _RemindersHeroSummary({
    required this.totalToCollect,
    required this.totalToPay,
    required this.collectCount,
    required this.payCount,
    required this.netBalance,
    required this.currencyCode,
    required this.isMasked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isNetPositive = !netBalance.isNegative;
    final gross = totalToCollect + totalToPay;
    final collectRatio = gross.isPositive
        ? totalToCollect.ratioTo(gross).clamp(0.05, 0.95)
        : 0.5;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'NET PENDING BALANCE',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isNetPositive
                          ? colors.secondaryContainer
                          : colors.error)
                      .withValues(alpha: 0.14),
                  borderRadius: AppRadius.pill,
                ),
                child: Text(
                  isNetPositive ? 'Receivable' : 'Payable',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isNetPositive
                        ? colors.secondaryContainer
                        : colors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoneyText(
              amount: netBalance.isZero ? Money.zero : netBalance.abs(),
              currencyCode: currencyCode,
              isMasked: isMasked,
              prefix: netBalance.isZero ? '' : (isNetPositive ? '+' : '-'),
              style: AppTextStyles.dataMonoHero(
                color: isNetPositive ? colors.secondaryContainer : colors.error,
              ).copyWith(fontSize: 28, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Proportional visual split bar
          ClipRRect(
            borderRadius: AppRadius.pill,
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  Expanded(
                    flex: (collectRatio * 100).round().clamp(1, 99),
                    child: Container(color: colors.secondaryContainer),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    flex: ((1 - collectRatio) * 100).round().clamp(1, 99),
                    child: Container(color: colors.error),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          Row(
            children: [
              Expanded(
                child: _SummaryMiniTile(
                  icon: Icons.south_west_rounded,
                  label: 'To Collect',
                  amount: formatCurrency(totalToCollect, currencyCode,
                      isMasked: isMasked),
                  countLabel: '$collectCount pending',
                  accentColor: colors.secondaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SummaryMiniTile(
                  icon: Icons.north_east_rounded,
                  label: 'To Pay',
                  amount: formatCurrency(totalToPay, currencyCode,
                      isMasked: isMasked),
                  countLabel: '$payCount pending',
                  accentColor: colors.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryMiniTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String amount;
  final String countLabel;
  final Color accentColor;

  const _SummaryMiniTile({
    required this.icon,
    required this.label,
    required this.amount,
    required this.countLabel,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: accentColor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: accentColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: AppTextStyles.labelCaps(color: accentColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                amount,
                style: AppTextStyles.titleMd(color: colors.onSurface)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Text(
            countLabel,
            style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Reminder Card
// =============================================================================

class _ReminderCard extends StatelessWidget {
  final UnsettledEntryInfo info;
  final String currencyCode;
  final bool isMasked;
  final bool isSettling;
  final VoidCallback onOpenPerson;
  final VoidCallback onRemind;
  final VoidCallback onSettle;

  const _ReminderCard({
    required this.info,
    required this.currencyCode,
    required this.isMasked,
    required this.isSettling,
    required this.onOpenPerson,
    required this.onRemind,
    required this.onSettle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isCollectible = info.entry.direction == LedgerDirection.owedToMe;
    final accentColor =
        isCollectible ? colors.secondaryContainer : colors.error;

    final Color urgencyColor;
    final String urgencyLabel;
    final IconData urgencyIcon;

    if (info.daysOverdue >= 90) {
      urgencyColor = colors.error;
      urgencyLabel = '${info.daysOverdue}d overdue';
      urgencyIcon = Icons.warning_amber_rounded;
    } else if (info.daysOverdue >= 30) {
      urgencyColor = Colors.amber;
      urgencyLabel = '${info.daysOverdue}d pending';
      urgencyIcon = Icons.schedule_rounded;
    } else {
      urgencyColor = colors.secondaryContainer;
      urgencyLabel = info.daysOverdue == 0 ? 'Today' : '${info.daysOverdue}d ago';
      urgencyIcon = Icons.fiber_manual_record_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.lgAll,
        child: InkWell(
          onTap: onOpenPerson,
          borderRadius: AppRadius.lgAll,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    MonogramAvatar(
                      name: info.person.name,
                      radius: 21,
                      fontSize: 14,
                    ),
                    const SizedBox(width: AppSpacing.sm + 2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info.person.name,
                            style: AppTextStyles.titleMd(color: colors.onSurface)
                                .copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('dd MMM yyyy').format(info.entry.date),
                            style: AppTextStyles.bodyXs(
                                color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${isCollectible ? '+' : '-'}${formatCurrency(info.entry.amount, currencyCode, isMasked: isMasked)}',
                              style: AppTextStyles.dataMonoHeadline(
                                      color: accentColor)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            isCollectible ? 'RECEIVE' : 'PAY',
                            style: AppTextStyles.labelCaps(
                                color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: urgencyColor.withValues(alpha: 0.13),
                        borderRadius: AppRadius.pill,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(urgencyIcon, size: 11, color: urgencyColor),
                          const SizedBox(width: 4),
                          Text(
                            urgencyLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: urgencyColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (info.entry.note != null &&
                        info.entry.note!.trim().isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.xs + 2),
                      Expanded(
                        child: Text(
                          '“${info.entry.note!.trim()}”',
                          style: AppTextStyles.bodySm(
                                  color: colors.onSurfaceVariant)
                              .copyWith(fontStyle: FontStyle.italic),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: AppSpacing.sm + 2),
                Row(
                  children: [
                    if (isCollectible) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onRemind,
                          icon: const Icon(Icons.chat_bubble_outline_rounded,
                              size: 15),
                          label: const Text('Remind'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.secondaryContainer,
                            side: BorderSide(
                              color: colors.secondaryContainer
                                  .withValues(alpha: 0.35),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.pill),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: isSettling ? null : onSettle,
                        icon: isSettling
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_rounded, size: 16),
                        label: Text(isCollectible ? 'Mark Paid' : 'Settle'),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.surfaceContainerHighest,
                          foregroundColor: colors.onSurface,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.pill),
                        ),
                      ),
                    ),
                    if (!isCollectible) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onOpenPerson,
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              size: 15),
                          label: const Text('Pay / View'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(
                              color: colors.error.withValues(alpha: 0.35),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.pill),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Controls & Empty States
// =============================================================================

class _SegmentTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accentColor;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.selected,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final activeColor = accentColor ?? colors.primary;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: AppRadius.pill,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? activeColor : colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _UrgencyChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accentColor;
  final VoidCallback onSelected;

  const _UrgencyChip({
    required this.label,
    required this.selected,
    this.accentColor,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final activeColor = accentColor ?? colors.primary;

    return GestureDetector(
      onTap: onSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.16)
              : colors.surfaceContainerLow,
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: selected ? activeColor : colors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? activeColor : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _FilteredEmptyView extends StatelessWidget {
  final VoidCallback onReset;

  const _FilteredEmptyView({required this.onReset});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.search_off_rounded, size: 54, color: colors.outline),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No reminders match this filter',
              style: AppTextStyles.titleMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            Text(
              'Try clearing your search query or urgency filter.',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonal(
              onPressed: onReset,
              child: const Text('Reset Filters'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllSettledEmptyView extends StatelessWidget {
  const _AllSettledEmptyView();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.secondaryContainer.withValues(alpha: 0.15),
              ),
              child: Icon(Icons.verified_rounded,
                  size: 46, color: colors.secondaryContainer),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'All Debts Settled!',
              style: AppTextStyles.headlineLgMobile(color: colors.onSurface),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'You have no pending payments or collections overdue. All personal ledger balances are fully settled.',
              style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
