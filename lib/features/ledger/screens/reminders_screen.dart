import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(unsettledEntriesWithPersonProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md),
          child: CircleAvatar(
            backgroundColor: colors.primaryContainer,
            child: Text('U',
                style: AppTextStyles.titleMd(color: colors.onPrimaryContainer)),
          ),
        ),
        title: Text('Reminders',
            style: AppTextStyles.titleMd(color: colors.onSurface)),
        actions: [
          IconButton(
            tooltip: 'Notification settings',
            icon: Icon(Icons.notifications_none_rounded, color: colors.outline),
            onPressed: () {},
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: entriesAsync.when(
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load reminders.',
          onRetry: () => ref.invalidate(unsettledEntriesWithPersonProvider),
        ),
        data: (entries) {
          if (entries.isEmpty) {
            return _EmptyReminders();
          }

          // Compute totals
          double totalOwe = 0;
          double totalOwedToMe = 0;
          for (final info in entries) {
            if (info.entry.direction == LedgerDirection.iOwe) {
              totalOwe += info.entry.amount;
            } else {
              totalOwedToMe += info.entry.amount;
            }
          }

          // Bucket entries
          final year = <UnsettledEntryInfo>[];
          final sixMonths = <UnsettledEntryInfo>[];
          final threeMonths = <UnsettledEntryInfo>[];
          final thirtyDays = <UnsettledEntryInfo>[];
          final recent = <UnsettledEntryInfo>[];

          for (final info in entries) {
            if (info.daysOverdue >= 365) {
              year.add(info);
            } else if (info.daysOverdue >= 180) {
              sixMonths.add(info);
            } else if (info.daysOverdue >= 90) {
              threeMonths.add(info);
            } else if (info.daysOverdue >= 30) {
              thirtyDays.add(info);
            } else {
              recent.add(info);
            }
          }

          // Sort each oldest-first (largest daysOverdue first)
          year.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));
          sixMonths.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));
          threeMonths.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));
          thirtyDays.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));
          recent.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));

          return ListView(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.lg),
            children: [
              // Header
              Text('Overdue',
                  style: AppTextStyles.displayLg(color: colors.onSurface)),
              const SizedBox(height: 4),
              Text('Unsettled entries requiring attention.',
                  style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
              const SizedBox(height: AppSpacing.xl),

              // Summary Card
              _SummaryCard(totalOwe: totalOwe, totalOwedToMe: totalOwedToMe),
              const SizedBox(height: AppSpacing.xl),

              // Buckets
              if (year.isNotEmpty)
                _BucketSection(
                  title: '1+ Year Overdue',
                  subtitle: 'Critical attention required',
                  items: year,
                  icon: Icons.event_busy_rounded,
                  iconBgColor: colors.error,
                  iconColor: colors.onError,
                  initiallyExpanded: true,
                ),
              if (sixMonths.isNotEmpty)
                _BucketSection(
                  title: '6+ Months Overdue',
                  items: sixMonths,
                  icon: Icons.history_rounded,
                  iconBgColor: colors.primary,
                  iconColor: colors.surface,
                ),
              if (threeMonths.isNotEmpty)
                _BucketSection(
                  title: '3+ Months Overdue',
                  items: threeMonths,
                  icon: Icons.update_rounded,
                  iconBgColor: colors.surfaceContainerHighest,
                  iconColor: colors.onSurfaceVariant,
                ),
              if (thirtyDays.isNotEmpty)
                _BucketSection(
                  title: '30+ Days Overdue',
                  items: thirtyDays,
                  icon: Icons.schedule_rounded,
                  iconBgColor: colors.surfaceContainerHighest,
                  iconColor: colors.onSurfaceVariant,
                ),
              if (recent.isNotEmpty)
                _BucketSection(
                  title: 'Recent (< 30 Days)',
                  items: recent,
                  icon: Icons.fiber_new_rounded,
                  iconBgColor: colors.surfaceContainerHighest,
                  iconColor: colors.onSurfaceVariant,
                ),

              const SizedBox(height: AppSpacing.xl + 80),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final double totalOwe;
  final double totalOwedToMe;

  const _SummaryCard({required this.totalOwe, required this.totalOwedToMe});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fmt = NumberFormat('#,##0.00');

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.cardBorder),
      ),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.lg),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TOTAL OUTSTANDING',
                    style: AppTextStyles.labelCaps(
                        color: colors.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text('₹${fmt.format(totalOwe)}',
                    style: AppTextStyles.titleMd(color: colors.error)),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TOTAL OWED TO YOU',
                    style: AppTextStyles.labelCaps(
                        color: colors.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text('₹${fmt.format(totalOwedToMe)}',
                    style:
                        AppTextStyles.titleMd(color: colors.secondaryContainer)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
class _BucketSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<UnsettledEntryInfo> items;
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final bool initiallyExpanded;

  const _BucketSection({
    required this.title,
    this.subtitle,
    required this.items,
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: colors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            tilePadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: 8),
            iconColor: colors.onSurfaceVariant,
            collapsedIconColor: colors.onSurfaceVariant,
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: AppRadius.smAll,
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: AppTextStyles.titleMd(color: colors.onSurface)),
                      if (subtitle != null)
                        Text(subtitle!,
                            style: AppTextStyles.bodySm(color: colors.error)),
                    ],
                  ),
                ),
                Text(
                  '${items.length}\nitem${items.length == 1 ? '' : 's'}',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
              ],
            ),
            children: [
              Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.25)),
              ...List.generate(items.length, (i) {
                final item = items[i];
                final isLast = i == items.length - 1;
                return Column(
                  children: [
                    _ReminderRow(info: item),
                    if (!isLast)
                      Divider(
                        height: 1,
                        indent: AppSpacing.md,
                        endIndent: AppSpacing.md,
                        color: colors.outlineVariant.withValues(alpha: 0.25),
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
class _ReminderRow extends StatelessWidget {
  final UnsettledEntryInfo info;

  const _ReminderRow({required this.info});

  String _getInitials(String name) {
    if (name.isEmpty) return '??';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fmt = NumberFormat('#,##0.00');
    final isPositive = info.entry.direction == LedgerDirection.owedToMe;

    final directionColor = isPositive ? colors.secondaryContainer : colors.error;

    return InkWell(
      onTap: () {
        context.push(AppRoutes.ledgerPersonDetail, extra: info.person);
      },
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            // Avatar (initials)
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  _getInitials(info.person.name),
                  style: AppTextStyles.titleMd(color: colors.onSurface),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),

            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.person.name,
                      style: AppTextStyles.titleMd(color: colors.onSurface)),
                  if (info.entry.note != null)
                    Text(info.entry.note!,
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis)
                  else
                    Text(
                      '${info.daysOverdue} days overdue',
                      style:
                          AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),

            // Amount
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isPositive ? '+' : '-'}₹${fmt.format(info.entry.amount)}',
                  style: AppTextStyles.dataMono(color: directionColor),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      color: colors.onSurfaceVariant,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isPositive ? 'YOU RECEIVE' : 'YOU PAY',
                      style: AppTextStyles.labelCaps(
                          color: colors.onSurfaceVariant),
                    ),
                  ],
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
class _EmptyReminders extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.thumb_up_alt_outlined, size: 72, color: colors.outline),
            const SizedBox(height: AppSpacing.lg),
            Text('All caught up!',
                style: AppTextStyles.titleMd(color: colors.onSurface)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'You have no unsettled entries requiring attention.',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
