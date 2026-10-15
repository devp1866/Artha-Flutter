import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../models/ledger_person.dart';
import '../providers/ledger_provider.dart';

// ─────────────────────────────────────────────
// Sort & Filter enums
// ─────────────────────────────────────────────
enum LedgerSort { highestBalance, mostOverdue, mostRecent }

extension LedgerSortLabel on LedgerSort {
  String get label => switch (this) {
        LedgerSort.highestBalance => 'Highest Balance',
        LedgerSort.mostOverdue => 'Most Overdue',
        LedgerSort.mostRecent => 'Recent',
      };
  String get key => name;
}

enum LedgerFilter { all, owesYou, youOwe, settled }

extension LedgerFilterLabel on LedgerFilter {
  String get label => switch (this) {
        LedgerFilter.all => 'All',
        LedgerFilter.owesYou => 'Owes You',
        LedgerFilter.youOwe => 'You Owe',
        LedgerFilter.settled => 'Settled',
      };
  String get key => name;
}

// ─────────────────────────────────────────────
// Prefs keys
// ─────────────────────────────────────────────
const _kSortKey = 'ledger_sort';
const _kFilterKey = 'ledger_filter';

// ─────────────────────────────────────────────
// PeopleScreen
// ─────────────────────────────────────────────
class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  LedgerSort _sort = LedgerSort.highestBalance;
  LedgerFilter _filter = LedgerFilter.all;
  bool _prefsLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final sortStr = prefs.getString(_kSortKey);
    final filterStr = prefs.getString(_kFilterKey);
    setState(() {
      if (sortStr != null) {
        _sort = LedgerSort.values.firstWhere((e) => e.key == sortStr,
            orElse: () => LedgerSort.highestBalance);
      }
      if (filterStr != null) {
        _filter = LedgerFilter.values.firstWhere((e) => e.key == filterStr,
            orElse: () => LedgerFilter.all);
      }
      _prefsLoaded = true;
    });
  }

  Future<void> _savePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSortKey, _sort.key);
    await prefs.setString(_kFilterKey, _filter.key);
  }

  void _setSort(LedgerSort s) {
    AppHaptics.selectionClick();
    setState(() => _sort = s);
    _savePrefs();
  }

  void _setFilter(LedgerFilter f) {
    AppHaptics.selectionClick();
    setState(() => _filter = f);
    _savePrefs();
  }

  Future<void> _confirmReset(BuildContext context) async {
    final colors = context.appColors;
    String input = '';
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: colors.surfaceContainerHigh,
          title: Text('Reset Personal Ledger', style: AppTextStyles.titleMd(color: colors.error)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'This will permanently delete all people and entries in your Personal Ledger. This action cannot be undone.',
                style: AppTextStyles.bodySm(color: colors.onSurface),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Type "RESET" to confirm:',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextFormField(
                autofocus: true,
                onChanged: (v) => input = v,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.surfaceContainerLowest,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (input.trim() == 'RESET') {
                  Navigator.pop(ctx, true);
                }
              },
              child: Text('Delete All', style: TextStyle(color: colors.error)),
            ),
          ],
        );
      }
    );

    if (confirm == true && mounted) {
      final repo = ref.read(ledgerRepositoryProvider);
      await repo.resetLedger();
      ref.invalidate(ledgerPeopleProvider);
      ref.invalidate(ledgerEntriesProvider);
      ref.invalidate(unsettledEntriesWithPersonProvider);
    }
  }

  List<PersonBalance> _applySortAndFilter(List<PersonBalance> all) {
    // 1. Filter
    var filtered = all.where((pb) {
      return switch (_filter) {
        LedgerFilter.all => true,
        LedgerFilter.owesYou => pb.netBalance > 0,
        LedgerFilter.youOwe => pb.netBalance < 0,
        LedgerFilter.settled => pb.netBalance == 0,
      };
    }).toList();

    // 2. Sort
    filtered.sort((a, b) {
      return switch (_sort) {
        LedgerSort.highestBalance =>
          b.netBalance.abs().compareTo(a.netBalance.abs()),
        LedgerSort.mostOverdue => () {
            final ad = a.oldestActiveDate;
            final bd = b.oldestActiveDate;
            if (ad == null && bd == null) return 0;
            if (ad == null) return 1;
            if (bd == null) return -1;
            return ad.compareTo(bd); // oldest first
          }(),
        LedgerSort.mostRecent => () {
            final al = a.latestActivityDate;
            final bl = b.latestActivityDate;
            if (al == null && bl == null) return 0;
            if (al == null) return 1;
            if (bl == null) return -1;
            return bl.compareTo(al); // most recent first
          }(),
      };
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final peopleAsync = ref.watch(ledgerPeopleProvider);

    if (!_prefsLoaded) {
      return Scaffold(
        backgroundColor: colors.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md),
          child: CircleAvatar(
            backgroundColor: colors.surfaceContainerHighest,
            child: Icon(Icons.person_outline_rounded,
                color: colors.onSurfaceVariant, size: 20),
          ),
        ),
        title: Text('Personal Ledger',
            style: AppTextStyles.titleMd(color: colors.onSurface)),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: colors.onSurfaceVariant),
            color: colors.surfaceContainerHigh,
            onSelected: (val) {
              if (val == 'reset') {
                _confirmReset(context);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'reset',
                child: Text('Reset Personal Ledger', style: AppTextStyles.bodyLg(color: colors.error)),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: peopleAsync.when(
        loading: () => const ListShimmer(),
        error: (e, _) => AppErrorView(
          message: 'Unable to load your ledger.',
          onRetry: () => ref.invalidate(ledgerPeopleProvider),
        ),
        data: (allPeople) {
          if (allPeople.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.people_outline_rounded,
              title: 'No people added',
              subtitle: 'Start tracking who owes you.',
            );
          }

          final displayed = _applySortAndFilter(allPeople);

          return Stack(
            children: [
              CustomScrollView(
                slivers: [
                  // ── Summary Cards ──────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
                      child: _SummarySection(people: allPeople),
                    ),
                  ),

                  // ── People Header + Sort ─────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md, AppSpacing.xl, AppSpacing.md, AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('People',
                              style: AppTextStyles.titleMd(
                                  color: colors.onSurface)),
                          const SizedBox(height: AppSpacing.md),
                          _SortFilterBar(
                            currentSort: _sort,
                            currentFilter: _filter,
                            onSortChanged: _setSort,
                            onFilterChanged: _setFilter,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── People list unified card ───────────────────────────
                  if (displayed.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyPeople(),
                    )
                  else
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: AppSpacing.md,
                          right: AppSpacing.md,
                          bottom: AppSpacing.xl + 100, // Space for FAB
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHigh,
                            borderRadius: AppRadius.lgAll,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: ClipRRect(
                            borderRadius: AppRadius.lgAll,
                            child: Column(
                              children: List.generate(displayed.length, (i) {
                                final pb = displayed[i];
                                final isLast = i == displayed.length - 1;
                                return Column(
                                  children: [
                                    _PersonTile(
                                      personBalance: pb,
                                      onTap: () {
                                        AppHaptics.lightImpact();
                                        context.push(
                                          AppRoutes.ledgerPersonDetail,
                                          extra: pb.person,
                                        );
                                      },
                                      onDelete: () => _deletePerson(context, pb.person),
                                      onEdit: () => _editPerson(context, pb.person),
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
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deletePerson(BuildContext context, LedgerPerson person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text('Delete ${person.name}?'),
        content: const Text(
            'This will permanently delete this person and all their entries.'),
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
    if (ok == true) {
      await ref.read(ledgerRepositoryProvider).deletePerson(person.id);
      ref.invalidate(ledgerPeopleProvider);
    }
  }

  Future<void> _editPerson(BuildContext context, LedgerPerson person) async {
    final ctrl = TextEditingController(text: person.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: const Text('Edit Name'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await ref
          .read(ledgerRepositoryProvider)
          .updatePerson(person.copyWith(name: newName));
      ref.invalidate(ledgerPeopleProvider);
    }
  }
}

// ─────────────────────────────────────────────
// Summary Section — 3 distinct stacked cards
// ─────────────────────────────────────────────
class _SummarySection extends StatelessWidget {
  final List<PersonBalance> people;

  const _SummarySection({required this.people});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fmt = NumberFormat('#,##0.00');

    double totalReceive = 0;
    double totalPay = 0;
    int receiveCount = 0;
    int payCount = 0;

    for (final pb in people) {
      if (pb.netBalance > 0) {
        totalReceive += pb.netBalance;
        receiveCount++;
      } else if (pb.netBalance < 0) {
        totalPay += pb.netBalance.abs();
        payCount++;
      }
    }
    final net = totalReceive - totalPay;

    final positiveColor = colors.secondaryContainer; // teal
    final negativeColor = colors.error;              // red/coral

    return Column(
      children: [
        // Net Position Card
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: colors.cardBorder),
          ),
          padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.xl, horizontal: AppSpacing.md),
          child: Column(
            children: [
              Text(
                'NET POSITION',
                style: AppTextStyles.labelCaps(
                    color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                net == 0
                    ? '₹0.00'
                    : '${net > 0 ? '+' : '-'}₹${fmt.format(net.abs())}',
                style: AppTextStyles.displayLg(
                  color: net > 0
                      ? positiveColor
                      : net < 0
                          ? negativeColor
                          : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Total Receive Card
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: colors.cardBorder),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "TOTAL YOU'LL RECEIVE",
                      style: AppTextStyles.labelCaps(
                          color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '₹${fmt.format(totalReceive)}',
                      style: AppTextStyles.titleMd(
                          color: positiveColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'from $receiveCount ${receiveCount == 1 ? 'person' : 'people'}',
                      style: AppTextStyles.bodySm(
                          color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Incoming funds indicator',
                child: Icon(Icons.arrow_downward_rounded,
                    color: positiveColor, size: 18),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Total Owe Card
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: colors.cardBorder),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "TOTAL YOU OWE",
                      style: AppTextStyles.labelCaps(
                          color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '₹${fmt.format(totalPay)}',
                      style: AppTextStyles.titleMd(
                          color: negativeColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'to $payCount ${payCount == 1 ? 'person' : 'people'}',
                      style: AppTextStyles.bodySm(
                          color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Outgoing funds indicator',
                child: Icon(Icons.arrow_upward_rounded,
                    color: negativeColor, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Sort & Filter bar (horizontal pills)
// ─────────────────────────────────────────────
class _SortFilterBar extends StatelessWidget {
  final LedgerSort currentSort;
  final LedgerFilter currentFilter;
  final ValueChanged<LedgerSort> onSortChanged;
  final ValueChanged<LedgerFilter> onFilterChanged;

  const _SortFilterBar({
    required this.currentSort,
    required this.currentFilter,
    required this.onSortChanged,
    required this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    
    Widget buildPill(String label, bool isSelected, VoidCallback onTap, {IconData? icon}) {
      return Padding(
        padding: const EdgeInsets.only(right: AppSpacing.sm),
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.surfaceContainerHighest
                  : Colors.transparent,
              borderRadius: AppRadius.pill,
              border: Border.all(
                color: isSelected
                    ? colors.outlineVariant
                    : colors.cardBorder,
              ),
            ),
            child: Row(
              children: [
                Text(
                  label,
                  style: AppTextStyles.bodySm(
                    color: isSelected
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 4),
                  Icon(icon,
                      size: 16,
                      color: isSelected
                          ? colors.onSurface
                          : colors.onSurfaceVariant),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filters Row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              Icon(Icons.filter_list_rounded, size: 16, color: colors.onSurfaceVariant),
              const SizedBox(width: 8),
              ...LedgerFilter.values.map((f) => buildPill(
                    f.label,
                    f == currentFilter,
                    () => onFilterChanged(f),
                  )),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Sorts Row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              Icon(Icons.sort_rounded, size: 16, color: colors.onSurfaceVariant),
              const SizedBox(width: 8),
              ...LedgerSort.values.map((s) => buildPill(
                    s.label,
                    s == currentSort,
                    () => onSortChanged(s),
                  )),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Person Tile (row inside unified card)
// ─────────────────────────────────────────────
class _PersonTile extends StatelessWidget {
  final PersonBalance personBalance;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _PersonTile({
    required this.personBalance,
    required this.onTap,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final person = personBalance.person;
    final net = personBalance.netBalance;
    final fmt = NumberFormat('#,##0.00');

    final positiveColor = colors.secondaryContainer; // teal — they owe me
    final negativeColor = colors.error;              // red/coral — I owe them

    final Color balanceColor;
    final String balanceLabel;
    final String directionLabel;

    if (net > 0) {
      balanceColor = positiveColor;
      balanceLabel = '+₹${fmt.format(net)}';
      directionLabel = 'They owe you';
    } else if (net < 0) {
      balanceColor = negativeColor;
      balanceLabel = '-₹${fmt.format(net.abs())}';
      directionLabel = 'You owe them';
    } else {
      balanceColor = colors.outline;
      balanceLabel = '₹0.00';
      directionLabel = 'Settled up';
    }

    return InkWell(
      onTap: onTap,
      onLongPress: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm + 4),
        child: Row(
          children: [
              // Avatar circle with initials or emoji
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: balanceColor.withValues(alpha: 0.15),
                  borderRadius: AppRadius.smAll, // Rounded square like mock
                ),
                child: Center(
                  child: Text(person.avatarEmoji,
                      style: const TextStyle(fontSize: 20)),
                ),
              ),
              const SizedBox(width: AppSpacing.md),

              // Name + Activity
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.name,
                        style: AppTextStyles.bodyLg(color: colors.onSurface)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),

              // Balance + Direction
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    balanceLabel,
                    style: AppTextStyles.dataMono(color: balanceColor),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    directionLabel,
                    style: AppTextStyles.bodySm(
                        color: colors.onSurfaceVariant),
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
// Empty state
// ─────────────────────────────────────────────
class _EmptyPeople extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline_rounded,
                size: 72, color: colors.outline),
            const SizedBox(height: AppSpacing.lg),
            Text('No people yet',
                style: AppTextStyles.titleMd(color: colors.onSurface)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Tap + to add an entry and create your first person.',
              style: AppTextStyles.bodySm(
                  color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
