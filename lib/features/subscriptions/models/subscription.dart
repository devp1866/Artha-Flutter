class Subscription {
  final String id;
  final String userId;
  final String name;
  final double amount;
  final String categoryId;
  final String billingCycle;
  final DateTime nextRenewalDate;
  final bool isActive;

  Subscription({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    required this.categoryId,
    required this.billingCycle,
    required this.nextRenewalDate,
    required this.isActive,
  });

  factory Subscription.fromMap(Map<String, dynamic> map) {
    return Subscription(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      amount: (map['amount'] as num).toDouble(),
      categoryId: map['category_id'] as String,
      billingCycle: map['billing_cycle'] as String,
      nextRenewalDate: DateTime.parse(map['next_renewal_date'] as String),
      isActive: map['is_active'] as bool,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'amount': amount,
      'category_id': categoryId,
      'billing_cycle': billingCycle,
      'next_renewal_date': '${nextRenewalDate.year}-${nextRenewalDate.month.toString().padLeft(2, '0')}-${nextRenewalDate.day.toString().padLeft(2, '0')}',
      'is_active': isActive,
    };
  }

  Map<String, dynamic> toInsertMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'user_id': userId,
      'name': name,
      'amount': amount,
      'category_id': categoryId,
      'billing_cycle': billingCycle,
      'next_renewal_date': '${nextRenewalDate.year}-${nextRenewalDate.month.toString().padLeft(2, '0')}-${nextRenewalDate.day.toString().padLeft(2, '0')}',
      'is_active': isActive,
    };
  }

  Subscription copyWith({
    String? id,
    String? userId,
    String? name,
    double? amount,
    String? categoryId,
    String? billingCycle,
    DateTime? nextRenewalDate,
    bool? isActive,
  }) {
    return Subscription(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      billingCycle: billingCycle ?? this.billingCycle,
      nextRenewalDate: nextRenewalDate ?? this.nextRenewalDate,
      isActive: isActive ?? this.isActive,
    );
  }

  // Calculate normalized monthly cost
  double get monthlyCost {
    switch (billingCycle) {
      case 'weekly':
        return amount * (52 / 12);
      case 'yearly':
        return amount / 12;
      case 'monthly':
      default:
        return amount;
    }
  }

  // Helper for notification ID
  int get notificationId => id.hashCode;
}
