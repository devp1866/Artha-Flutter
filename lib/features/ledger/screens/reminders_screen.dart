import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';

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

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(unsettledEntriesWithPersonProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back to Settings',
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: colors.onSurface, size: 20),
          onPressed: () => context.go(AppRoutes.settings),
        ),
        title: Text(
          'Payment Reminders',
          style: AppTextStyles.titleMd(color: colors.onSurface),
        ),
        actions: [
          IconButton(
            tooltip: 'Notification settings',
            icon: Icon(Icons.notifications_active_outlined,
                color: colors.onSurfaceVariant),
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

          // Calculate global metrics
          double totalToCollect = 0;
          double totalToPay = 0;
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

          // Apply search & filters
          final filtered = allEntries.where((info) {
            // Direction filter
            if (_directionFilter == ReminderDirectionFilter.toCollect &&
                info.entry.direction != LedgerDirection.owedToMe) {
              return false;
            }
            if (_directionFilter == ReminderDirectionFilter.toPay &&
                info.entry.direction != LedgerDirection.iOwe) {
              return false;
            }

            // Urgency filter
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

            // Search query
            if (_searchQuery.isNotEmpty) {
              final q = _searchQuery.toLowerCase();
              final matchesPerson =
                  info.person.name.toLowerCase().contains(q);
              final matchesNote =
                  (info.entry.note ?? '').toLowerCase().contains(q);
              if (!matchesPerson && !matchesNote) {
                return false;
              }
            }

            return true;
          }).toList();

          // Sort most urgent (largest daysOverdue) first
          filtered.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));

          return ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            children: [
              // ── Summary Overview Hero Card ──────────────────────────
              _RemindersHeroSummary(
                totalToCollect: totalToCollect,
                totalToPay: totalToPay,
                collectCount: collectCount,
                payCount: payCount,
                netBalance: netBalance,
              ),
              const SizedBox(height: AppSpacing.md),

              // ── Search Bar ───────────────────────────────────────────
              TextField(
                controller: _searchCtrl,
                onChanged: (val) {
                  setState(() => _searchQuery = val.trim());
                },
                style: AppTextStyles.bodyLg(color: colors.onSurface),
                decoration: InputDecoration(
                  hintText: 'Search by person name or note...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: colors.surfaceContainerLow,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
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

              // ── Direction Filter Chips ──────────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _DirectionChip(
                      label: 'All (${allEntries.length})',
                      selected:
                          _directionFilter == ReminderDirectionFilter.all,
                      onSelected: () {
                        AppHaptics.selectionClick();
                        setState(() =>
                            _directionFilter = ReminderDirectionFilter.all);
                      },
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _DirectionChip(
                      label: 'To Collect ($collectCount)',
                      selected: _directionFilter ==
                          ReminderDirectionFilter.toCollect,
                      accentColor: colors.secondaryContainer,
                      onSelected: () {
                        AppHaptics.selectionClick();
                        setState(() => _directionFilter =
                            ReminderDirectionFilter.toCollect);
                      },
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _DirectionChip(
                      label: 'To Pay ($payCount)',
                      selected:
                          _directionFilter == ReminderDirectionFilter.toPay,
                      accentColor: colors.error,
                      onSelected: () {
                        AppHaptics.selectionClick();
                        setState(() =>
                            _directionFilter = ReminderDirectionFilter.toPay);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),

              // ── Urgency Filter Chips ────────────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _UrgencyChip(
                      label: 'All Urgencies',
                      selected: _urgencyFilter == ReminderUrgencyFilter.all,
                      onSelected: () {
                        AppHaptics.selectionClick();
                        setState(() =>
                            _urgencyFilter = ReminderUrgencyFilter.all);
                      },
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _UrgencyChip(
                      label: 'Urgent (90d+)',
                      selected: _urgencyFilter == ReminderUrgencyFilter.urgent,
                      accentColor: colors.error,
                      onSelected: () {
                        AppHaptics.selectionClick();
                        setState(() =>
                            _urgencyFilter = ReminderUrgencyFilter.urgent);
                      },
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _UrgencyChip(
                      label: 'Pending (30–90d)',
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
                      label: 'Recent (< 30d)',
                      selected: _urgencyFilter == ReminderUrgencyFilter.recent,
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

              // ── Active Filters Reset Banner ──────────────────────────
              if (_directionFilter != ReminderDirectionFilter.all ||
                  _urgencyFilter != ReminderUrgencyFilter.all ||
                  _searchQuery.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    children: [
                      Icon(Icons.filter_list_rounded,
                          size: 14, color: colors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Showing ${filtered.length} of ${allEntries.length} reminders',
                        style: AppTextStyles.bodySm(color: colors.primary),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() {
                            _directionFilter = ReminderDirectionFilter.all;
                            _urgencyFilter = ReminderUrgencyFilter.all;
                            _searchQuery = '';
                            _searchCtrl.clear();
                          });
                        },
                        child: Text(
                          'Reset all',
                          style: AppTextStyles.labelCaps(
                                  color: colors.onSurfaceVariant)
                              .copyWith(decoration: TextDecoration.underline),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Reminders List ───────────────────────────────────────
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
                ...filtered.map((info) => _ReminderCard(info: info)),

              const SizedBox(height: 80),
            ],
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
  final double totalToCollect;
  final double totalToPay;
  final int collectCount;
  final int payCount;
  final double netBalance;

  const _RemindersHeroSummary({
    required this.totalToCollect,
    required this.totalToPay,
    required this.collectCount,
    required this.payCount,
    required this.netBalance,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fmt = NumberFormat('#,##0.00');
    final isNetPositive = netBalance >= 0;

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'OUTSTANDING POSITION',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isNetPositive
                      ? colors.secondaryContainer.withValues(alpha: 0.15)
                      : colors.error.withValues(alpha: 0.15),
                  borderRadius: AppRadius.pill,
                ),
                child: Text(
                  isNetPositive
                      ? 'Net: +₹${fmt.format(netBalance)} to collect'
                      : 'Net: -₹${fmt.format(netBalance.abs())} to pay',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isNetPositive
                        ? colors.secondaryContainer
                        : colors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              // To Collect
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(
                      color: colors.secondaryContainer.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.arrow_downward_rounded,
                              size: 14, color: colors.secondaryContainer),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'To Collect',
                              style: AppTextStyles.labelCaps(
                                  color: colors.secondaryContainer),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${fmt.format(totalToCollect)}',
                        style: AppTextStyles.titleMd(
                          color: colors.secondaryContainer,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '$collectCount pending item${collectCount == 1 ? '' : 's'}',
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // To Pay
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(
                      color: colors.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.arrow_upward_rounded,
                              size: 14, color: colors.error),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'To Pay',
                              style:
                                  AppTextStyles.labelCaps(color: colors.error),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${fmt.format(totalToPay)}',
                        style: AppTextStyles.titleMd(
                          color: colors.error,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '$payCount pending item${payCount == 1 ? '' : 's'}',
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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

  const _ReminderCard({required this.info});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fmt = NumberFormat('#,##0.00');
    final isCollectible = info.entry.direction == LedgerDirection.owedToMe;
    final accentColor =
        isCollectible ? colors.secondaryContainer : colors.error;

    // Urgency styling
    Color urgencyColor;
    String urgencyLabel;
    IconData urgencyIcon;

    if (info.daysOverdue >= 90) {
      urgencyColor = colors.error;
      urgencyLabel = '${info.daysOverdue}d overdue (Critical)';
      urgencyIcon = Icons.error_outline_rounded;
    } else if (info.daysOverdue >= 30) {
      urgencyColor = Colors.amber;
      urgencyLabel = '${info.daysOverdue}d overdue';
      urgencyIcon = Icons.access_time_rounded;
    } else {
      urgencyColor = colors.secondaryContainer;
      urgencyLabel = info.daysOverdue == 0
          ? 'Active today'
          : '${info.daysOverdue}d ago';
      urgencyIcon = Icons.schedule_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Avatar, Name, Urgency Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surfaceContainerHighest,
                  border: Border.all(color: accentColor, width: 2),
                ),
                child: Center(
                  child: Text(
                    info.person.avatarInitials,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Name & Date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.person.name,
                      style: AppTextStyles.titleMd(color: colors.onSurface),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Logged on ${DateFormat('dd MMM yyyy').format(info.entry.date)}',
                      style: AppTextStyles.bodySm(
                          color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              // Amount
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isCollectible ? '+' : '-'}₹${fmt.format(info.entry.amount)}',
                    style: AppTextStyles.titleMd(color: accentColor),
                  ),
                  Text(
                    isCollectible ? 'YOU RECEIVE' : 'YOU PAY',
                    style: AppTextStyles.labelCaps(
                        color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),

          // Urgency Badge & Note
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: urgencyColor.withValues(alpha: 0.12),
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                      color: urgencyColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(urgencyIcon, size: 12, color: urgencyColor),
                    const SizedBox(width: 4),
                    Text(
                      urgencyLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: urgencyColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (info.entry.note != null &&
                  info.entry.note!.trim().isNotEmpty) ...[
                const SizedBox(width: AppSpacing.xs),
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

          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.sm),

          // Action Dock
          Row(
            children: [
              if (isCollectible) ...[
                // Send reminder button (WhatsApp / SMS)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      AppHaptics.mediumImpact();
                      final note = info.entry.note != null &&
                              info.entry.note!.trim().isNotEmpty
                          ? ' for "${info.entry.note!.trim()}"'
                          : '';
                      final shareText =
                          'Hi ${info.person.name}, friendly reminder regarding the pending balance of ₹${fmt.format(info.entry.amount)}$note recorded on Artha. Please settle up via UPI when convenient. Thank you!';
                      await Share.share(shareText);
                    },
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('Send Reminder'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.secondaryContainer,
                      side: BorderSide(
                        color: colors.secondaryContainer
                            .withValues(alpha: 0.4),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () {
                    AppHaptics.selectionClick();
                    context.push(AppRoutes.ledgerPersonDetail,
                        extra: info.person);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurface,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.pill),
                  ),
                  child: Text(isCollectible ? 'View / Settle' : 'Settle Debt'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Chips & Empty States
// =============================================================================

class _DirectionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accentColor;
  final VoidCallback onSelected;

  const _DirectionChip({
    required this.label,
    required this.selected,
    this.accentColor,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final activeColor = accentColor ?? colors.primaryContainer;

    return GestureDetector(
      onTap: onSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.18)
              : colors.surfaceContainerLow,
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: selected ? activeColor : colors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? activeColor : colors.onSurfaceVariant,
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.15)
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
