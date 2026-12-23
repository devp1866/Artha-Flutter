import '../../../core/utils/money.dart';

class Subscription {
  final String id;
  final String userId;
  final String name;
  final Money amount;
  final String categoryId;
  final String billingCycle;
  final DateTime nextRenewalDate;
  final bool isActive;
  final String? updatedAt;

  Subscription({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    required this.categoryId,
    required this.billingCycle,
    required this.nextRenewalDate,
    required this.isActive,
    this.updatedAt,
  });

  factory Subscription.fromMap(Map<String, dynamic> map) {
    return Subscription(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      name: map['name'] as String,
      amount: Money.fromMap(map),
      categoryId: map['category_id'] as String,
      billingCycle: map['billing_cycle'] as String,
      nextRenewalDate: DateTime.parse(map['next_renewal_date'] as String),
      isActive: map['is_active'] as bool,
      updatedAt: map['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'amount_paise': amount.minorUnits,
      'category_id': categoryId,
      'billing_cycle': billingCycle,
      'next_renewal_date': '${nextRenewalDate.year}-${nextRenewalDate.month.toString().padLeft(2, '0')}-${nextRenewalDate.day.toString().padLeft(2, '0')}',
      'is_active': isActive,
      if (updatedAt != null) 'updated_at': updatedAt,
    };
  }

  Map<String, dynamic> toInsertMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'user_id': userId,
      'name': name,
      'amount': amount.toDecimalString(),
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
    Money? amount,
    String? categoryId,
    String? billingCycle,
    DateTime? nextRenewalDate,
    bool? isActive,
    String? updatedAt,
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
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // Calculate normalized monthly cost using exact rational arithmetic.
  Money get monthlyCost {
    switch (billingCycle) {
      case 'weekly':
        return amount.multiplyByFraction(52, 12);
      case 'yearly':
        return amount.divideByInt(12);
      case 'monthly':
      default:
        return amount;
    }
  }

  // Helper for notification ID
  int get notificationId => id.hashCode;
}
