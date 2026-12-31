import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/motion/animated_money_text.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../models/ledger_person.dart';
import '../widgets/monogram_avatar.dart';
import '../providers/ledger_provider.dart';
import '../../../core/services/widget_service.dart';

// ─────────────────────────────────────────────
// Sort & Filter enums
// ─────────────────────────────────────────────
enum LedgerSort { highestBalance, mostOverdue, mostRecent }

extension LedgerSortLabel on LedgerSort {
  String get label => switch (this) {
        LedgerSort.highestBalance => 'Highest Balance',
        LedgerSort.mostOverdue => 'Most Overdue',
        LedgerSort.mostRecent => 'Recent Activity',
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
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncLedgerWidget(ref.read(ledgerPeopleProvider).valueOrNull);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
          title: Text('Reset Personal Ledger',
              style: AppTextStyles.titleMd(color: colors.error)),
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
      },
    );

    if (confirm == true && mounted) {
      final repo = ref.read(ledgerRepositoryProvider);
      await repo.resetLedger();
      ref.invalidate(ledgerPeopleProvider);
      ref.invalidate(ledgerEntriesProvider);
      ref.invalidate(unsettledEntriesWithPersonProvider);
      WidgetService.updateLedgerWidget(
        netBalance: Money.zero,
        youllGet: Money.zero,
        youOwe: Money.zero,
      );
      AppHaptics.mediumImpact();
    }
  }

  void _syncLedgerWidget(List<PersonBalance>? people) {
    if (people == null) return;
    Money totalReceive = Money.zero;
    Money totalPay = Money.zero;
    for (final pb in people) {
      if (pb.netBalance.isPositive) {
        totalReceive += pb.netBalance;
      } else if (pb.netBalance.isNegative) {
        totalPay += pb.netBalance.abs();
      }
    }
    WidgetService.updateLedgerWidget(
      netBalance: totalReceive - totalPay,
      youllGet: totalReceive,
      youOwe: totalPay,
      currencyCode: ref.read(currencyProvider),
    );
  }

  List<PersonBalance> _applySortAndFilter(List<PersonBalance> all) {
    // 1. Filter by category
    var filtered = all.where((pb) {
      return switch (_filter) {
        LedgerFilter.all => true,
        LedgerFilter.owesYou => pb.netBalance.isPositive,
        LedgerFilter.youOwe => pb.netBalance.isNegative,
        LedgerFilter.settled => pb.netBalance.isZero,
      };
    }).toList();

    // 2. Filter by search query
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      filtered = filtered
          .where((pb) => pb.person.name.toLowerCase().contains(q))
          .toList();
    }

    // 3. Sort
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
    ref.listen<AsyncValue<List<PersonBalance>>>(ledgerPeopleProvider, (_, next) {
      _syncLedgerWidget(next.valueOrNull);
    });

    if (!_prefsLoaded) {
      return Scaffold(
        backgroundColor: colors.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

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
        title: Row(
          children: [
            Icon(Icons.handshake_outlined,
                color: colors.secondaryContainer, size: 22),
            const SizedBox(width: AppSpacing.sm),
            Text('Personal Ledger',
                style: AppTextStyles.titleMd(color: colors.onSurface)),
          ],
        ),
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
                child: Row(
                  children: [
                    Icon(Icons.delete_forever_rounded,
                        color: colors.error, size: 20),
                    const SizedBox(width: AppSpacing.sm),
                    Text('Reset Ledger',
                        style: AppTextStyles.bodyLg(color: colors.error)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: SmoothStateSwitcher(
        alignment: Alignment.topCenter,
        child: peopleAsync.when(
          loading: () => const ListShimmer(key: ValueKey('people_loading')),
          error: (e, _) => AppErrorView(
            key: const ValueKey('people_error'),
            message: 'Unable to load your ledger.',
            onRetry: () => ref.invalidate(ledgerPeopleProvider),
          ),
          data: (allPeople) {
            if (allPeople.isEmpty) {
              return const EmptyStateWidget(
                key: ValueKey('people_empty'),
                icon: Icons.people_outline_rounded,
                title: 'No people added',
                subtitle: 'Start tracking who owes you and who you owe.',
              );
            }

            final displayed = _applySortAndFilter(allPeople);

          // Compute counts for filter pills
          final totalCount = allPeople.length;
          final receiveCount = allPeople.where((p) => p.netBalance.isPositive).length;
          final payCount = allPeople.where((p) => p.netBalance.isNegative).length;
          final settledCount = allPeople.where((p) => p.netBalance.isZero).length;

          return CustomScrollView(
            slivers: [
              // ── Unified Net Position Hero Card ──────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
                  child: _UnifiedNetPositionCard(people: allPeople),
                ),
              ),

              // ── Search & Filter Controls ─────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search Bar with Sort menu
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: AppRadius.mdAll,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (val) =>
                                    setState(() => _searchQuery = val),
                                style: AppTextStyles.bodySm(color: colors.onSurface),
                                decoration: InputDecoration(
                                  hintText: 'Search people...',
                                  hintStyle: AppTextStyles.bodySm(
                                      color: colors.onSurfaceVariant),
                                  prefixIcon: Icon(Icons.search_rounded,
                                      size: 18, color: colors.onSurfaceVariant),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(Icons.close_rounded,
                                              size: 16,
                                              color: colors.onSurfaceVariant),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        )
                                      : null,
                                  border: InputBorder.none,
                                  contentPadding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          // Sort Menu Button
                          PopupMenuButton<LedgerSort>(
                            icon: Container(
                              height: 44,
                              width: 44,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: AppRadius.mdAll,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Icon(Icons.sort_rounded,
                                  size: 20, color: colors.onSurfaceVariant),
                            ),
                            tooltip: 'Sort by',
                            color: colors.surfaceContainerHigh,
                            initialValue: _sort,
                            onSelected: _setSort,
                            itemBuilder: (context) => LedgerSort.values
                                .map(
                                  (s) => PopupMenuItem(
                                    value: s,
                                    child: Row(
                                      children: [
                                        Icon(
                                          s == _sort
                                              ? Icons.radio_button_checked_rounded
                                              : Icons.radio_button_unchecked_rounded,
                                          size: 18,
                                          color: s == _sort
                                              ? colors.secondaryContainer
                                              : colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Text(s.label,
                                            style: AppTextStyles.bodySm(
                                                color: colors.onSurface)),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      // Filter Pills
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        child: Row(
                          children: [
                            _buildFilterChip(
                              label: 'All',
                              count: totalCount,
                              isSelected: _filter == LedgerFilter.all,
                              onTap: () => _setFilter(LedgerFilter.all),
                              colors: colors,
                            ),
                            _buildFilterChip(
                              label: 'Owes You',
                              count: receiveCount,
                              isSelected: _filter == LedgerFilter.owesYou,
                              onTap: () => _setFilter(LedgerFilter.owesYou),
                              colors: colors,
                              accentColor: colors.secondaryContainer,
                            ),
                            _buildFilterChip(
                              label: 'You Owe',
                              count: payCount,
                              isSelected: _filter == LedgerFilter.youOwe,
                              onTap: () => _setFilter(LedgerFilter.youOwe),
                              colors: colors,
                              accentColor: colors.error,
                            ),
                            _buildFilterChip(
                              label: 'Settled',
                              count: settledCount,
                              isSelected: _filter == LedgerFilter.settled,
                              onTap: () => _setFilter(LedgerFilter.settled),
                              colors: colors,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── People List Unified Container ───────────────────────────
              if (displayed.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyFilteredPeople(hasSearch: _searchQuery.isNotEmpty),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.md,
                      right: AppSpacing.md,
                      top: AppSpacing.xs,
                      bottom: AppSpacing.xl + 100, // Space for bottom nav & FAB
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
                                  onQuickAdd: () {
                                    AppHaptics.mediumImpact();
                                    context.push(
                                        '${AppRoutes.ledgerAddEntry}?personId=${pb.person.id}');
                                  },
                                  onDelete: () =>
                                      _deletePerson(context, pb.person),
                                  onEdit: () =>
                                      _editPerson(context, pb.person),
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
          );
        },
      ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
    required AppColorsExtension colors,
    Color? accentColor,
  }) {
    final effectiveAccent = accentColor ?? colors.secondaryContainer;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.pill,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 4, vertical: AppSpacing.xs + 2),
          decoration: BoxDecoration(
            color: isSelected
                ? effectiveAccent.withValues(alpha: 0.16)
                : colors.surfaceContainerHigh,
            borderRadius: AppRadius.pill,
            border: Border.all(
              color: isSelected ? effectiveAccent : colors.cardBorder,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyles.bodySm(
                  color: isSelected ? effectiveAccent : colors.onSurfaceVariant,
                ).copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? effectiveAccent.withValues(alpha: 0.24)
                      : colors.surfaceContainerHighest,
                  borderRadius: AppRadius.pill,
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? effectiveAccent : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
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
            'This will permanently delete this person and all their ledger history.'),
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
      AppHaptics.mediumImpact();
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
    if (newName != null && newName.isNotEmpty && newName != person.name) {
      await ref
          .read(ledgerRepositoryProvider)
          .updatePerson(person.copyWith(name: newName));
      ref.invalidate(ledgerPeopleProvider);
      AppHaptics.lightImpact();
    }
  }
}

// ─────────────────────────────────────────────
// Unified Luminous Net Position Hero Card
// ─────────────────────────────────────────────
class _UnifiedNetPositionCard extends ConsumerWidget {
  final List<PersonBalance> people;

  const _UnifiedNetPositionCard({required this.people});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);

    Money totalReceive = Money.zero;
    Money totalPay = Money.zero;
    int receiveCount = 0;
    int payCount = 0;

    for (final pb in people) {
      if (pb.netBalance.isPositive) {
        totalReceive += pb.netBalance;
        receiveCount++;
      } else if (pb.netBalance.isNegative) {
        totalPay += pb.netBalance.abs();
        payCount++;
      }
    }
    final net = totalReceive - totalPay;

    final positiveColor = colors.secondaryContainer; // Teal / Emerald
    final negativeColor = colors.error;              // Coral / Rose
    final neutralColor = colors.onSurface;

    final primaryColor = net.isPositive
        ? positiveColor
        : net.isNegative
            ? negativeColor
            : neutralColor;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
        border: Border.all(
          color: !net.isZero
              ? primaryColor.withValues(alpha: 0.28)
              : colors.cardBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'NET POSITION',
                style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.12),
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                    color: primaryColor.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      net.isPositive
                          ? Icons.trending_up_rounded
                          : net.isNegative
                              ? Icons.trending_down_rounded
                              : Icons.check_circle_outline_rounded,
                      size: 13,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      net.isPositive
                          ? 'Overall: People owe you'
                          : net.isNegative
                              ? 'Overall: You owe'
                              : 'All settled up',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Big Bold Net Position Figure (dynamic currency + tabular mono)
          AnimatedMoneyText(
            amount: net.isZero ? Money.zero : net.abs(),
            currencyCode: currencyCode,
            prefix: net.isZero ? '' : (net.isPositive ? '+' : '-'),
            style: AppTextStyles.dataMonoHero(color: primaryColor).copyWith(
              fontSize: 34,
              letterSpacing: -0.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Divider
          Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: 0.25),
          ),
          const SizedBox(height: AppSpacing.md),

          // Dual Side-by-Side Breakdown Metrics
          Row(
            children: [
              // You'll Receive Card
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm + 2),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(
                      color: positiveColor.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.arrow_downward_rounded,
                              size: 14, color: positiveColor),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              "YOU'LL RECEIVE",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: colors.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatCurrency(totalReceive, currencyCode),
                        style: AppTextStyles.titleMd(color: positiveColor)
                            .copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'from $receiveCount ${receiveCount == 1 ? 'person' : 'people'}',
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),

              // You Owe Card
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm + 2),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(
                      color: negativeColor.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.arrow_upward_rounded,
                              size: 14, color: negativeColor),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              "YOU OWE",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: colors.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatCurrency(totalPay, currencyCode),
                        style: AppTextStyles.titleMd(color: negativeColor)
                            .copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'to $payCount ${payCount == 1 ? 'person' : 'people'}',
                        style: AppTextStyles.bodySm(
                            color: colors.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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

// ─────────────────────────────────────────────
// Person Tile (row inside unified card)
// ─────────────────────────────────────────────
class _PersonTile extends ConsumerWidget {
  final PersonBalance personBalance;
  final VoidCallback onTap;
  final VoidCallback onQuickAdd;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _PersonTile({
    required this.personBalance,
    required this.onTap,
    required this.onQuickAdd,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final currencyCode = ref.watch(currencyProvider);
    final person = personBalance.person;
    final net = personBalance.netBalance;

    final positiveColor = colors.secondaryContainer; // teal — they owe me
    final negativeColor = colors.error;              // red/coral — I owe them

    final Color balanceColor;
    final String balanceLabel;
    final String directionLabel;

    if (net.isPositive) {
      balanceColor = positiveColor;
      balanceLabel = '+${formatCurrency(net, currencyCode)}';
      directionLabel = 'Owes you';
    } else if (net.isNegative) {
      balanceColor = negativeColor;
      balanceLabel = '-${formatCurrency(net.abs(), currencyCode)}';
      directionLabel = 'You owe';
    } else {
      balanceColor = colors.onSurfaceVariant;
      balanceLabel = formatCurrency(Money.zero, currencyCode);
      directionLabel = 'Settled up';
    }

    // Relative activity subtitle
    String activityText = 'All settled up';
    if (!net.isZero && personBalance.oldestActiveDate != null) {
      final days =
          DateTime.now().difference(personBalance.oldestActiveDate!).inDays;
      if (days <= 0) {
        activityText = 'Active since today';
      } else if (days == 1) {
        activityText = 'Active for 1 day';
      } else {
        activityText = 'Active for $days days';
      }
    } else if (personBalance.latestActivityDate != null) {
      final days =
          DateTime.now().difference(personBalance.latestActivityDate!).inDays;
      if (days <= 0) {
        activityText = 'Last activity today';
      } else {
        activityText = 'Last activity $days days ago';
      }
    }

    return InkWell(
      onTap: onTap,
      onLongPress: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm + 4),
        child: Row(
          children: [
            // Samsung / Apple Style Monogram Avatar
            MonogramAvatar(
              name: person.name,
              radius: 23,
              fontSize: 15,
            ),
            const SizedBox(width: AppSpacing.md),

            // Name + Relative Activity
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name,
                    style: AppTextStyles.bodyLg(color: colors.onSurface)
                        .copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    activityText,
                    style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            // Balance + Direction
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  balanceLabel,
                  style: AppTextStyles.dataMono(color: balanceColor).copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  directionLabel,
                  style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.xs),

            // 1-Tap Quick "+ Add" action button
            IconButton(
              icon: Icon(Icons.add_circle_outline_rounded,
                  size: 22, color: colors.secondaryContainer),
              tooltip: 'Add entry for ${person.name}',
              onPressed: onQuickAdd,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Empty Filtered State
// ─────────────────────────────────────────────
class _EmptyFilteredPeople extends StatelessWidget {
  final bool hasSearch;
  const _EmptyFilteredPeople({required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasSearch ? Icons.search_off_rounded : Icons.filter_alt_off_rounded,
              size: 56,
              color: colors.outline,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              hasSearch ? 'No matching people found' : 'No people in this filter',
              style: AppTextStyles.titleMd(color: colors.onSurface),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              hasSearch
                  ? 'Try checking for typos or searching a different name.'
                  : 'Change your filter above to view other ledger entries.',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
