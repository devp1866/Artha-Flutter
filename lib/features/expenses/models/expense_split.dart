import '../../../core/utils/money.dart';

class SplitParticipant {
  final String personId;
  final String personName;
  final Money amount;

  const SplitParticipant({
    required this.personId,
    required this.personName,
    required this.amount,
  });

  SplitParticipant copyWith({
    String? personId,
    String? personName,
    Money? amount,
  }) {
    return SplitParticipant(
      personId: personId ?? this.personId,
      personName: personName ?? this.personName,
      amount: amount ?? this.amount,
    );
  }

  Map<String, dynamic> toMap() => {
        'personId': personId,
        'personName': personName,
        'amount_paise': amount.minorUnits,
      };

  factory SplitParticipant.fromMap(Map<String, dynamic> map) =>
      SplitParticipant(
        personId: map['personId'] as String,
        personName: map['personName'] as String,
        amount: Money.fromMap(map),
      );
}

class ExpenseSplitData {
  final bool isSplitEnabled;
  final Money totalBill;
  final Money myShare;
  final List<SplitParticipant> participants;
  final bool isEquallySplit;

  const ExpenseSplitData({
    this.isSplitEnabled = false,
    required this.totalBill,
    required this.myShare,
    required this.participants,
    this.isEquallySplit = true,
  });

  factory ExpenseSplitData.initial(Money totalBill) {
    return ExpenseSplitData(
      isSplitEnabled: false,
      totalBill: totalBill,
      myShare: totalBill,
      participants: const [],
      isEquallySplit: true,
    );
  }

  Money get friendsTotal =>
      Money.sum(participants.map((p) => p.amount));

  bool get isValid {
    if (!isSplitEnabled || participants.isEmpty) return true;
    if (myShare.isNegative) return false;
    if (participants.any((p) => p.amount.isNegative)) return false;
    return (myShare + friendsTotal) == totalBill;
  }

  /// Recalculates equal shares deterministically using integer minor units.
  /// Leftover paise are assigned +1 at a time starting with the user (index 0),
  /// then friends in list order, so shares always sum exactly to [totalBill].
  static ExpenseSplitData computeEqualSplit({
    required bool isSplitEnabled,
    required Money totalBill,
    required List<SplitParticipant> participants,
  }) {
    if (participants.isEmpty || !totalBill.isPositive) {
      return ExpenseSplitData(
        isSplitEnabled: isSplitEnabled,
        totalBill: totalBill,
        myShare: totalBill,
        participants: participants
            .map((p) => p.copyWith(amount: Money.zero))
            .toList(),
        isEquallySplit: true,
      );
    }

    final shares = totalBill.splitEqually(participants.length + 1);
    final calculatedMyShare = shares.first;
    final updatedParticipants = List<SplitParticipant>.generate(
      participants.length,
      (i) => participants[i].copyWith(amount: shares[i + 1]),
    );

    return ExpenseSplitData(
      isSplitEnabled: isSplitEnabled,
      totalBill: totalBill,
      myShare: calculatedMyShare,
      participants: updatedParticipants,
      isEquallySplit: true,
    );
  }

  /// Recalculates [myShare] in custom split mode with exact minor-unit math.
  static ExpenseSplitData computeCustomSplit({
    required bool isSplitEnabled,
    required Money totalBill,
    required List<SplitParticipant> participants,
  }) {
    final friendsTotal = Money.sum(participants.map((p) => p.amount));
    final calculatedMyShare = totalBill - friendsTotal;

    return ExpenseSplitData(
      isSplitEnabled: isSplitEnabled,
      totalBill: totalBill,
      myShare: calculatedMyShare,
      participants: participants,
      isEquallySplit: false,
    );
  }

  ExpenseSplitData copyWith({
    bool? isSplitEnabled,
    Money? totalBill,
    Money? myShare,
    List<SplitParticipant>? participants,
    bool? isEquallySplit,
  }) {
    return ExpenseSplitData(
      isSplitEnabled: isSplitEnabled ?? this.isSplitEnabled,
      totalBill: totalBill ?? this.totalBill,
      myShare: myShare ?? this.myShare,
      participants: participants ?? this.participants,
      isEquallySplit: isEquallySplit ?? this.isEquallySplit,
    );
  }
}
