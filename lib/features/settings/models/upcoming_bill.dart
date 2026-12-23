import '../../../core/utils/money.dart';

class UpcomingBill {
  final String id;
  final String name;
  final Money amount;
  final String? categoryId;
  final DateTime dueDate;
  final bool isSubscription;
  final String frequency; // 'monthly', 'yearly'

  const UpcomingBill({
    required this.id,
    required this.name,
    required this.amount,
    this.categoryId,
    required this.dueDate,
    required this.isSubscription,
    this.frequency = 'monthly',
  });

  bool get isDueToday {
    final now = DateTime.now();
    return dueDate.year == now.year &&
        dueDate.month == now.month &&
        dueDate.day == now.day;
  }

  bool get isOverdue {
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.isBefore(today);
  }

  int get daysUntilDue {
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.difference(today).inDays;
  }
}
