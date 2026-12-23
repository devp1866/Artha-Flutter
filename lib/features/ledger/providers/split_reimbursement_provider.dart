import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';

class SplitReimbursement {
  final String entryId;
  final String personName;
  final Money amount;
  final DateTime recoveredAt;

  const SplitReimbursement({
    required this.entryId,
    required this.personName,
    required this.amount,
    required this.recoveredAt,
  });

  Map<String, dynamic> toJson() => {
        'entryId': entryId,
        'personName': personName,
        'amount_paise': amount.minorUnits,
        'recoveredAt': recoveredAt.toIso8601String(),
      };

  factory SplitReimbursement.fromJson(Map<String, dynamic> json) =>
      SplitReimbursement(
        entryId: json['entryId'] as String,
        personName: json['personName'] as String? ?? '',
        amount: Money.fromMap(json),
        recoveredAt: DateTime.parse(json['recoveredAt'] as String),
      );
}

/// Pure helper returning total split reimbursements recovered inside [month].
Money computeMonthReimbursementTotal(
  List<SplitReimbursement> items,
  DateTime month,
) {
  return Money.sum(
    items
        .where((r) =>
            r.recoveredAt.year == month.year &&
            r.recoveredAt.month == month.month)
        .map((r) => r.amount),
  );
}

class SplitReimbursementNotifier
    extends StateNotifier<List<SplitReimbursement>> {
  final String? _userId;

  SplitReimbursementNotifier(this._userId) : super(const []) {
    if (_userId != null) {
      _load();
    }
  }

  String get _storageKey => 'split_reimbursements_v1_${_userId ?? 'anon'}';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map(SplitReimbursement.fromJson)
          .toList();
      if (mounted) {
        state = parsed;
      }
    } catch (e, st) {
      reportNonFatal(e, st, 'split_reimbursement.load');
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(state.map((e) => e.toJson()).toList()),
    );
  }

  bool isReimbursed(String entryId) =>
      state.any((r) => r.entryId == entryId);

  Future<void> recordReimbursement({
    required String entryId,
    required String personName,
    required Money amount,
    DateTime? recoveredAt,
  }) async {
    if (!amount.isPositive) return;
    final record = SplitReimbursement(
      entryId: entryId,
      personName: personName,
      amount: amount,
      recoveredAt: recoveredAt ?? DateTime.now(),
    );
    state = [
      ...state.where((r) => r.entryId != entryId),
      record,
    ];
    await _persist();
  }

  Future<void> removeByEntryId(String entryId) async {
    if (!isReimbursed(entryId)) return;
    state = state.where((r) => r.entryId != entryId).toList();
    await _persist();
  }
}

final splitReimbursementProvider = StateNotifierProvider<
    SplitReimbursementNotifier, List<SplitReimbursement>>((ref) {
  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id;
  return SplitReimbursementNotifier(userId);
});

final monthlyReimbursementsTotalProvider =
    Provider.family<Money, DateTime>((ref, month) {
  final list = ref.watch(splitReimbursementProvider);
  return computeMonthReimbursementTotal(list, month);
});
