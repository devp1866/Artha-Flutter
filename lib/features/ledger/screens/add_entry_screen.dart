import 'package:flutter/material.dart';
import '../../../core/services/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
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
      _amountCtrl.text = e.amount.toString();
      _noteCtrl.text = e.note ?? '';
      _date = e.date;
      _isSettled = e.isSettled;
      _selectedPersonId = e.personId;
      // Note: we can't easily populate personName here without Riverpod read,
      // but in build we check allPeople to fill it if missing.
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
        final existing = allPeople.where((p) => p.name.toLowerCase() == personName.toLowerCase()).toList();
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
          amount: double.parse(_amountCtrl.text.trim()),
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
          amount: double.parse(_amountCtrl.text.trim()),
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
      
      double netBalance = 0;
      for (final e in activeEntries) {
        final sign = e.direction == LedgerDirection.owedToMe ? 1.0 : -1.0;
        netBalance += sign * e.amount;
      }

      if (activeEntries.isNotEmpty && netBalance.abs() < 0.01) {
        if (mounted) {
          final shouldSettle = await showDialog<bool>(
            context: context,
            builder: (ctx) {
              final colors = ctx.appColors;
              return AlertDialog(
                backgroundColor: colors.surfaceContainerHigh,
                title: Text('Balance Settled', style: AppTextStyles.titleMd(color: colors.onSurface)),
                content: Text('The net balance for this person is now exactly zero. Would you like to mark all their active entries as settled?',
                  style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('Keep Active', style: AppTextStyles.titleMd(color: colors.secondaryContainer)),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(backgroundColor: colors.secondaryContainer),
                    child: Text('Mark Settled', style: AppTextStyles.titleMd(color: colors.onSecondaryContainer)),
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

      AppHaptics.lightImpact();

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
      backgroundColor:
          isError ? context.appColors.error : context.appColors.secondaryContainer,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Widget _buildSectionLabel(String label, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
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
    
    // Watch people to power the autocomplete
    final peopleAsync = ref.watch(ledgerPeopleProvider);
    final allPeople = peopleAsync.valueOrNull?.map((pb) => pb.person).toList() ?? [];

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

    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLowest,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back_rounded, color: colors.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text(widget.existingEntry != null ? 'Edit Entry' : 'Add Entry',
            style: AppTextStyles.titleMd(color: colors.onSurface)),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh, // matching the dark card bg
              borderRadius: AppRadius.lgAll,
              border: Border.all(color: colors.cardBorder),
            ),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Direction ──────────────────────────────
                _buildSectionLabel('DIRECTION', context),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: AppRadius.smAll,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      _DirectionToggle(
                        label: 'I Gave',
                        selected: isGave,
                        onTap: () => setState(() => _direction = LedgerDirection.owedToMe),
                      ),
                      _DirectionToggle(
                        label: 'I Received',
                        selected: !isGave,
                        onTap: () => setState(() => _direction = LedgerDirection.iOwe),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Amount ─────────────────────────────────
                _buildSectionLabel('AMOUNT', context),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: AppTextStyles.displayLg(color: colors.onSurfaceVariant).copyWith(fontSize: 40, height: 1.2),
                  decoration: InputDecoration(
                    prefixText: '₹ ',
                    prefixStyle: AppTextStyles.displayLg(color: colors.onSurfaceVariant).copyWith(fontSize: 40, height: 1.2),
                    hintText: '0.00',
                    hintStyle: AppTextStyles.displayLg(color: colors.outline).copyWith(fontSize: 40, height: 1.2),
                    filled: true,
                    fillColor: colors.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.all(AppSpacing.md),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.secondaryContainer),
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
                const SizedBox(height: AppSpacing.lg),

                // ── To / From (Auto-suggest) ───────────────
                _buildSectionLabel('TO / FROM', context),
                RawAutocomplete<LedgerPerson>(
                  textEditingController: _personCtrl,
                  focusNode: _personFocusNode,
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text.isEmpty) {
                      return const Iterable<LedgerPerson>.empty();
                    }
                    return allPeople.where((person) =>
                        person.name.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                  },
                  displayStringForOption: (option) => option.name,
                  onSelected: (selection) {
                    _selectedPersonId = selection.id;
                    _personFocusNode.unfocus();
                  },
                  fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
                    return TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      onEditingComplete: onEditingComplete,
                      onChanged: (v) {
                        // If they change the text, clear the selected ID
                        // so we know it might be a new person.
                        _selectedPersonId = null; 
                      },
                      style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.person_outline_rounded, color: colors.onSurfaceVariant),
                        hintText: 'Name or Organization',
                        hintStyle: AppTextStyles.bodyLg(color: colors.outline),
                        filled: true,
                        fillColor: colors.surfaceContainerLowest,
                        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.smAll,
                          borderSide: BorderSide(color: colors.cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.smAll,
                          borderSide: BorderSide(color: colors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.smAll,
                          borderSide: BorderSide(color: colors.secondaryContainer),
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
                        elevation: 4.0,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.smAll,
                          side: BorderSide(color: colors.cardBorder),
                        ),
                        color: colors.surfaceContainerHigh,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 200, maxWidth: 300),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (BuildContext context, int index) {
                              final option = options.elementAt(index);
                              return InkWell(
                                onTap: () {
                                  onSelected(option);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: Text(option.name, style: AppTextStyles.bodyLg(color: colors.onSurface)),
                                ),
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
                  borderRadius: AppRadius.smAll,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      border: Border.all(color: colors.cardBorder),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_outlined, color: colors.onSurfaceVariant, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Text(DateFormat('MM/dd/yyyy').format(_date),
                            style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Note (Optional) ────────────────────────
                _buildSectionLabel('NOTE (OPTIONAL)', context),
                TextFormField(
                  controller: _noteCtrl,
                  style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
                  maxLines: 4,
                  minLines: 3,
                  decoration: InputDecoration(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(bottom: 48), // align top
                      child: Icon(Icons.description_outlined, color: colors.onSurfaceVariant),
                    ),
                    hintText: 'What was this for?',
                    hintStyle: AppTextStyles.bodyLg(color: colors.outline),
                    filled: true,
                    fillColor: colors.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smAll,
                      borderSide: BorderSide(color: colors.secondaryContainer),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // Divider
                Divider(color: colors.cardBorder, height: 1),
                const SizedBox(height: AppSpacing.lg),

                // ── Mark as Settled ────────────────────────
                InkWell(
                  onTap: () => setState(() => _isSettled = !_isSettled),
                  borderRadius: AppRadius.smAll,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _isSettled,
                            onChanged: (v) => setState(() => _isSettled = v ?? false),
                            activeColor: colors.secondaryContainer,
                            checkColor: colors.onSecondaryContainer,
                            side: BorderSide(color: colors.outline, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text('Mark as Settled', style: AppTextStyles.bodyLg(color: colors.onSurface)),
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
                              strokeWidth: 2, color: colors.onSecondaryContainer),
                        )
                      : const Icon(Icons.save_outlined, size: 20),
                  label: Text(widget.existingEntry != null ? 'Update Entry' : 'Save Entry',
                      style: AppTextStyles.titleMd(color: colors.onSecondaryContainer).copyWith(fontWeight: FontWeight.w500)),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.secondaryContainer,
                    foregroundColor: colors.onSecondaryContainer,
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Cancel Button ──────────────────────────
                OutlinedButton(
                  onPressed: () => context.pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    side: BorderSide(color: colors.cardBorder),
                    shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
                  ),
                  child: Text('Cancel', style: AppTextStyles.titleMd(color: colors.secondaryContainer).copyWith(fontWeight: FontWeight.w500)),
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
  final bool selected;
  final VoidCallback onTap;

  const _DirectionToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          decoration: BoxDecoration(
            color: selected ? colors.secondaryContainer : Colors.transparent,
            borderRadius: AppRadius.smAll,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyLg(
              color: selected ? colors.onSecondaryContainer : colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
