class SplitParticipant {
  final String personId;
  final String personName;
  final double amount;

  const SplitParticipant({
    required this.personId,
    required this.personName,
    required this.amount,
  });

  SplitParticipant copyWith({
    String? personId,
    String? personName,
    double? amount,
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
        'amount': amount,
      };

  factory SplitParticipant.fromMap(Map<String, dynamic> map) =>
      SplitParticipant(
        personId: map['personId'] as String,
        personName: map['personName'] as String,
        amount: (map['amount'] as num).toDouble(),
      );
}

class ExpenseSplitData {
  final bool isSplitEnabled;
  final double totalBill;
  final double myShare;
  final List<SplitParticipant> participants;
  final bool isEquallySplit;

  const ExpenseSplitData({
    this.isSplitEnabled = false,
    required this.totalBill,
    required this.myShare,
    required this.participants,
    this.isEquallySplit = true,
  });

  factory ExpenseSplitData.initial(double totalBill) {
    return ExpenseSplitData(
      isSplitEnabled: false,
      totalBill: totalBill,
      myShare: totalBill,
      participants: const [],
      isEquallySplit: true,
    );
  }

  double get friendsTotal =>
      participants.fold(0.0, (sum, p) => sum + p.amount);

  bool get isValid {
    if (!isSplitEnabled || participants.isEmpty) return true;
    if (myShare < 0) return false;
    return (myShare + friendsTotal - totalBill).abs() < 0.05;
  }

  /// Recalculates shares when totalBill changes or participants are added/removed in equal split mode
  static ExpenseSplitData computeEqualSplit({
    required bool isSplitEnabled,
    required double totalBill,
    required List<SplitParticipant> participants,
  }) {
    if (participants.isEmpty || totalBill <= 0) {
      return ExpenseSplitData(
        isSplitEnabled: isSplitEnabled,
        totalBill: totalBill,
        myShare: totalBill,
        participants: participants
            .map((p) => p.copyWith(amount: 0.0))
            .toList(),
        isEquallySplit: true,
      );
    }

    final totalCount = participants.length + 1; // User + friends
    final rawShare = totalBill / totalCount;
    // Round to 2 decimal places for friends
    final friendShare = (rawShare * 100).round() / 100.0;
    final totalFriendsShare = friendShare * participants.length;
    // User pays the difference so exact sum matches totalBill
    final calculatedMyShare =
        ((totalBill - totalFriendsShare) * 100).round() / 100.0;

    return ExpenseSplitData(
      isSplitEnabled: isSplitEnabled,
      totalBill: totalBill,
      myShare: calculatedMyShare >= 0 ? calculatedMyShare : 0.0,
      participants: participants
          .map((p) => p.copyWith(amount: friendShare))
          .toList(),
      isEquallySplit: true,
    );
  }

  /// Recalculates myShare when in custom split mode
  static ExpenseSplitData computeCustomSplit({
    required bool isSplitEnabled,
    required double totalBill,
    required List<SplitParticipant> participants,
  }) {
    final friendsTotal =
        participants.fold(0.0, (sum, p) => sum + p.amount);
    final calculatedMyShare =
        ((totalBill - friendsTotal) * 100).round() / 100.0;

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
    double? totalBill,
    double? myShare,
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
