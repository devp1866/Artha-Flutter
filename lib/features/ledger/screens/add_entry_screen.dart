import 'package:flutter/material.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/services/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/motion/press_scale.dart';
import '../models/ledger_entry.dart';
import '../models/ledger_person.dart';
import '../providers/ledger_provider.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/services/notification_service.dart';

class AddEntryScreen extends ConsumerStatefulWidget {
  final String? preselectedPersonId;
  final LedgerEntry? existingEntry;
  const AddEntryScreen({super.key, this.preselectedPersonId, this.existingEntry});

  @override
  ConsumerState<AddEntryScreen> createState() => _AddEntryScreenState();
}

class _AddEntryScreenState extends ConsumerState<AddEntryScreen> {
  // Logic state
  LedgerDirection _direction = LedgerDirection.owedToMe; // "I Gave" = they owe me
  final _amountCtrl = TextEditingController();
  final _personCtrl = TextEditingController();
  final _personFocusNode = FocusNode();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  bool _isSettled = false;
  bool _isSaving = false;

  String? _selectedPersonId;

  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    if (widget.existingEntry != null) {
      final e = widget.existingEntry!;
      _direction = e.direction;
      _amountCtrl.text = e.amount.toInputString();
      _noteCtrl.text = e.note ?? '';
      _date = e.date;
      _isSettled = e.isSettled;
      _selectedPersonId = e.personId;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _personCtrl.dispose();
    _personFocusNode.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    AppHaptics.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: context.appColors.secondaryContainer,
                onPrimary: context.appColors.onSecondaryContainer,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _addAmountPreset(Money amountToAdd) {
    AppHaptics.selectionClick();
    final current = Money.tryParse(_amountCtrl.text) ?? Money.zero;
    final total = current + amountToAdd;
    _amountCtrl.text = total.toInputString();
    setState(() {});
  }

  Future<void> _save(List<LedgerPerson> allPeople) async {
    if (!_formKey.currentState!.validate()) return;

    final personName = _personCtrl.text.trim();
    if (personName.isEmpty) {
      _showSnack('Please enter a name or organization.', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;

    final repo = ref.read(ledgerRepositoryProvider);

    try {
      // Find person by exact name (case-insensitive) or create new
      String personId = _selectedPersonId ?? '';

      if (personId.isEmpty) {
        final existing = allPeople
            .where((p) => p.name.toLowerCase() == personName.toLowerCase())
            .toList();
        if (existing.isNotEmpty) {
          personId = existing.first.id;
        } else {
          final newPerson = await repo.insertPerson(LedgerPerson(
            id: '',
            userId: userId,
            name: personName,
            createdAt: DateTime.now(),
          ));
          personId = newPerson.id;
        }
      }

      // Create or update entry
      LedgerEntry savedEntry;
      if (widget.existingEntry != null) {
        savedEntry = widget.existingEntry!.copyWith(
          personId: personId,
          amount: Money.parse(_amountCtrl.text.trim()),
          direction: _direction,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          date: _date,
          isSettled: _isSettled,
        );
        await repo.updateEntry(savedEntry);
      } else {
        savedEntry = await repo.insertEntry(LedgerEntry(
          id: '',
          userId: userId,
          personId: personId,
          amount: Money.parse(_amountCtrl.text.trim()),
          direction: _direction,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          date: _date,
          isSettled: _isSettled,
          createdAt: DateTime.now(),
        ));
      }

      // Handle Notifications
      if (_isSettled) {
        await NotificationService().cancelLedgerReminders(savedEntry.id);
      } else {
        await NotificationService().scheduleLedgerReminders(
          entryId: savedEntry.id,
          entryDate: savedEntry.date,
          personId: personId,
          personName: personName,
          amount: savedEntry.amount,
          isOwedToMe: savedEntry.direction == LedgerDirection.owedToMe,
        );
      }

      // Check if net balance became zero (and there are active entries)
      final allEntries = await repo.fetchEntriesForPerson(personId);
      final activeEntries = allEntries.where((e) => !e.isSettled).toList();

      Money netBalance = Money.zero;
      for (final e in activeEntries) {
        final delta = e.direction == LedgerDirection.owedToMe
            ? e.amount
            : -e.amount;
        netBalance += delta;
      }

      if (activeEntries.isNotEmpty && netBalance.isZero) {
        if (mounted) {
          final shouldSettle = await showDialog<bool>(
            context: context,
            builder: (ctx) {
              final colors = ctx.appColors;
              return AlertDialog(
                backgroundColor: colors.surfaceContainerHigh,
                title: Text('Balance Settled',
                    style: AppTextStyles.titleMd(color: colors.onSurface)),
                content: Text(
                    'The net balance for this person is now exactly zero. Would you like to mark all their active entries as settled?',
                    style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('Keep Active',
                        style: AppTextStyles.titleMd(
                            color: colors.secondaryContainer)),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                        backgroundColor: colors.secondaryContainer),
                    child: Text('Mark Settled',
                        style: AppTextStyles.titleMd(
                            color: colors.onSecondaryContainer)),
                  ),
                ],
              );
            },
          );

          if (shouldSettle == true) {
            await repo.settleAllForPerson(personId);
          }
        }
      }

      ref.invalidate(ledgerPeopleProvider);
      ref.invalidate(ledgerEntriesProvider(personId));
      ref.invalidate(unsettledEntriesWithPersonProvider);

      AppHaptics.mediumImpact();

      if (mounted) context.pop();
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError
          ? context.appColors.error
          : context.appColors.secondaryContainer,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Widget _buildSectionLabel(String label, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        label,
        style: AppTextStyles.labelCaps(
            color: context.appColors.onSurfaceVariant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final peopleAsync = ref.watch(ledgerPeopleProvider);
    final allPeople =
        peopleAsync.valueOrNull?.map((pb) => pb.person).toList() ?? [];

    // Pre-fill if personId was passed and name is currently empty
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_personCtrl.text.isEmpty &&
          (_selectedPersonId != null || widget.preselectedPersonId != null)) {
        final pid = _selectedPersonId ?? widget.preselectedPersonId;
        final match = allPeople.where((p) => p.id == pid).toList();
        if (match.isNotEmpty && _personCtrl.text != match.first.name) {
          _personCtrl.text = match.first.name;
          _selectedPersonId = match.first.id;
        }
      }
    });

    final isGave = _direction == LedgerDirection.owedToMe;
    final activeAccent =
        isGave ? colors.secondaryContainer : colors.error;
    final currencyCode = ref.watch(currencyProvider);
    final currencySymbol = getCurrencySymbol(currencyCode);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              size: 20, color: colors.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.existingEntry != null ? 'Edit Ledger Entry' : 'Add Ledger Entry',
          style: AppTextStyles.titleMd(color: colors.onSurface),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: AppRadius.lgAll,
              border: Border.all(color: colors.cardBorder),
            ),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Direction Toggle ──────────────────────────────
                _buildSectionLabel('TRANSFER DIRECTION', context),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      _DirectionToggle(
                        label: 'You Gave',
                        icon: Icons.arrow_outward_rounded,
                        selected: isGave,
                        accentColor: colors.secondaryContainer,
                        onAccentColor: colors.onSecondaryContainer,
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() => _direction = LedgerDirection.owedToMe);
                        },
                      ),
                      _DirectionToggle(
                        label: 'You Received',
                        icon: Icons.arrow_downward_rounded,
                        selected: !isGave,
                        accentColor: colors.error,
                        onAccentColor: colors.onError,
                        onTap: () {
                          AppHaptics.selectionClick();
                          setState(() => _direction = LedgerDirection.iOwe);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Amount Input ─────────────────────────────────
                _buildSectionLabel('AMOUNT', context),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: AppTextStyles.dataMonoHero(color: colors.onSurface)
                      .copyWith(fontSize: 36, height: 1.2),
                  decoration: InputDecoration(
                    prefixText: '$currencySymbol ',
                    prefixStyle: AppTextStyles.dataMonoHero(color: activeAccent)
                        .copyWith(fontSize: 36, height: 1.2),
                    hintText: '0.00',
                    hintStyle: AppTextStyles.dataMonoHero(color: colors.outline)
                        .copyWith(fontSize: 36, height: 1.2),
                    filled: true,
                    fillColor: colors.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.all(AppSpacing.md),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide: BorderSide(color: activeAccent, width: 1.8),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter an amount';
                    final val = double.tryParse(v.trim());
                    if (val == null) return 'Invalid amount';
                    if (val <= 0) return 'Must be greater than 0';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.xs),

                // Quick Amount Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [100, 500, 1000, 2000].map((amt) {
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ActionChip(
                          label: Text('+$currencySymbol$amt'),
                          onPressed: () => _addAmountPreset(Money.fromMajor(amt)),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Recent Contacts Horizontal Rail ──────────────
                if (allPeople.isNotEmpty && widget.existingEntry == null) ...[
                  _buildSectionLabel('FREQUENT CONTACTS', context),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: allPeople.map((p) {
                        final isSelected = _selectedPersonId == p.id ||
                            _personCtrl.text.trim().toLowerCase() ==
                                p.name.toLowerCase();
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xs),
                          child: InkWell(
                            onTap: () {
                              AppHaptics.selectionClick();
                              setState(() {
                                _selectedPersonId = p.id;
                                _personCtrl.text = p.name;
                              });
                            },
                            borderRadius: AppRadius.pill,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? activeAccent.withValues(alpha: 0.18)
                                    : colors.surfaceContainerLowest,
                                borderRadius: AppRadius.pill,
                                border: Border.all(
                                  color: isSelected
                                      ? activeAccent
                                      : colors.cardBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 11,
                                    backgroundColor: isSelected
                                        ? activeAccent
                                        : colors.surfaceContainerHighest,
                                    child: Text(
                                      p.avatarInitials,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected
                                            ? Colors.white
                                            : colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    p.name,
                                    style: AppTextStyles.bodySm(
                                      color: isSelected
                                          ? colors.onSurface
                                          : colors.onSurfaceVariant,
                                    ).copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // ── To / From (Auto-suggest) ───────────────
                _buildSectionLabel('PERSON OR ORGANIZATION', context),
                RawAutocomplete<LedgerPerson>(
                  textEditingController: _personCtrl,
                  focusNode: _personFocusNode,
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text.isEmpty) {
                      return const Iterable<LedgerPerson>.empty();
                    }
                    return allPeople.where((person) => person.name
                        .toLowerCase()
                        .contains(textEditingValue.text.toLowerCase()));
                  },
                  displayStringForOption: (option) => option.name,
                  onSelected: (selection) {
                    AppHaptics.selectionClick();
                    setState(() {
                      _selectedPersonId = selection.id;
                      _personCtrl.text = selection.name;
                    });
                    _personFocusNode.unfocus();
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onEditingComplete) {
                    return TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      onEditingComplete: onEditingComplete,
                      onChanged: (v) {
                        _selectedPersonId = null;
                      },
                      style:
                          AppTextStyles.bodyLg(color: colors.onSurface),
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.person_outline_rounded,
                            color: colors.onSurfaceVariant),
                        hintText: 'Enter name (e.g. Rahul Sharma)',
                        hintStyle:
                            AppTextStyles.bodyLg(color: colors.outline),
                        filled: true,
                        fillColor: colors.surfaceContainerLowest,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.md),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide: BorderSide(color: colors.cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide: BorderSide(color: colors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide:
                              BorderSide(color: activeAccent, width: 1.8),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        return null;
                      },
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 6.0,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.mdAll,
                          side: BorderSide(color: colors.cardBorder),
                        ),
                        color: colors.surfaceContainerHigh,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                              maxHeight: 220, maxWidth: 320),
                          child: ListView.separated(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              color: colors.cardBorder,
                            ),
                            itemBuilder: (BuildContext context, int index) {
                              final option = options.elementAt(index);
                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: colors.surfaceContainerHighest,
                                  child: Text(option.avatarInitials,
                                      style: const TextStyle(fontSize: 11)),
                                ),
                                title: Text(option.name,
                                    style: AppTextStyles.bodyLg(
                                        color: colors.onSurface)),
                                onTap: () => onSelected(option),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Date ───────────────────────────────────
                _buildSectionLabel('DATE', context),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: AppRadius.mdAll,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md, vertical: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      border: Border.all(color: colors.cardBorder),
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_outlined,
                            color: colors.onSurfaceVariant, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Text(DateFormat('dd MMM, yyyy').format(_date),
                            style: AppTextStyles.bodyLg(color: colors.onSurface)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Note (Optional) ────────────────────────
                _buildSectionLabel('NOTE (OPTIONAL)', context),
                TextFormField(
                  controller: _noteCtrl,
                  style: AppTextStyles.bodyLg(color: colors.onSurface),
                  maxLines: 3,
                  decoration: InputDecoration(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(bottom: 36),
                      child: Icon(Icons.description_outlined,
                          color: colors.onSurfaceVariant),
                    ),
                    hintText: 'What was this entry for? (e.g. Dinner, Rent)',
                    hintStyle: AppTextStyles.bodyLg(color: colors.outline),
                    filled: true,
                    fillColor: colors.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md, vertical: AppSpacing.md),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                      borderSide:
                          BorderSide(color: activeAccent, width: 1.8),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Mark as Settled ────────────────────────
                InkWell(
                  onTap: () {
                    AppHaptics.selectionClick();
                    setState(() => _isSettled = !_isSettled);
                  },
                  borderRadius: AppRadius.mdAll,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _isSettled,
                            onChanged: (v) {
                              AppHaptics.selectionClick();
                              setState(() => _isSettled = v ?? false);
                            },
                            activeColor: colors.secondaryContainer,
                            checkColor: colors.onSecondaryContainer,
                            side: BorderSide(
                                color: colors.outline, width: 1.5),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text('Mark as Settled immediately',
                            style: AppTextStyles.bodyLg(
                                color: colors.onSurface)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // ── Save Button ────────────────────────────
                FilledButton.icon(
                  onPressed: _isSaving ? null : () => _save(allPeople),
                  icon: _isSaving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.onPrimaryContainer),
                        )
                      : const Icon(Icons.check_circle_outline_rounded, size: 20),
                  label: Text(
                      widget.existingEntry != null
                          ? 'Update Entry'
                          : 'Save Ledger Entry',
                      style: AppTextStyles.titleMd(
                              color: colors.onPrimaryContainer)
                          .copyWith(fontWeight: FontWeight.w600)),
                  style: FilledButton.styleFrom(
                    backgroundColor: activeAccent,
                    foregroundColor: colors.onPrimaryContainer,
                    padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md),
                    shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.mdAll),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DirectionToggle extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accentColor;
  final Color onAccentColor;
  final VoidCallback onTap;

  const _DirectionToggle({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accentColor,
    required this.onAccentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Expanded(
      child: PressScale(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            curve: AppMotion.curveOf(context, AppMotion.standard),
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.md - 2,
              horizontal: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: selected ? accentColor : Colors.transparent,
              borderRadius: AppRadius.mdAll,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? onAccentColor : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? onAccentColor : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
