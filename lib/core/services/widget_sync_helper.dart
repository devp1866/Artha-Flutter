import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/analytics/providers/budget_provider.dart';
import '../../features/categories/providers/category_provider.dart';
import '../../features/expenses/providers/expense_provider.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/providers/ledger_provider.dart';
import '../categories/app_categories.dart';
import '../providers/currency_provider.dart';
import '../supabase/supabase_provider.dart';
import '../utils/currency_formatter.dart';
import 'widget_service.dart';

/// Synchronizes ALL Home Screen Widgets (Spend, Quick Add, Budget Pulse,
/// Category Analytics, Personal Ledger) using real current-calendar-month data
/// from the offline-first repositories so widgets never drift or reset to zero.
Future<void> refreshWidgetsFromRepo(dynamic ref) async {
  try {
    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) return;

    final now = DateTime.now();
    final activeMonth = DateTime(now.year, now.month);
    final monthLabel = DateFormat('MMMM yyyy').format(activeMonth);
    final currency = ref.read(currencyProvider) as String;
    final categories = ref.read(categoryProvider) as List<AppCategory>;

    // 1. Fetch current calendar month expenses + budgets (offline-first cached)
    final expenseRepo = ref.read(expenseRepositoryProvider);
    final budgetRepo = ref.read(budgetRepositoryProvider);
    final ledgerRepo = ref.read(ledgerRepositoryProvider);

    final expenses =
        await expenseRepo.fetchMonth(userId: userId, month: activeMonth);
    final budgets = await budgetRepo.fetchForMonth(
      userId: userId,
      year: activeMonth.year,
      month: activeMonth.month,
    );

    final totalSpent = expenses.fold<double>(0.0, (s, e) => s + e.amount);

    final overallBudgets =
        budgets.where((b) => b.categoryId == null).toList();
    final double totalBudget = overallBudgets.isNotEmpty
        ? overallBudgets.fold<double>(0.0, (s, b) => s + b.amount)
        : budgets.fold<double>(0.0, (s, b) => s + b.amount);

    final double? remainingBudget = totalBudget > 0
        ? (totalBudget - totalSpent).clamp(0.0, double.infinity)
        : null;

    await WidgetService.updateMonthlyTotal(
      total: totalSpent,
      monthLabel: monthLabel,
      budgetRemaining: remainingBudget,
      budgetTotal: totalBudget > 0 ? totalBudget : null,
      currencyCode: currency,
    );

    // 2. Category Breakdown
    final Map<String, double> categoryTotals = {};
    for (final e in expenses) {
      categoryTotals[e.categoryId] =
          (categoryTotals[e.categoryId] ?? 0.0) + e.amount;
    }
    final sortedEntries = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final categoryBreakdown = <Map<String, dynamic>>[];
    for (final entry in sortedEntries) {
      final cat = categories.firstWhere(
        (c) => c.id == entry.key,
        orElse: () => const AppCategory(
          id: '',
          name: 'General',
          icon: Icons.tag_rounded,
          color: Color(0xFF8B5CF6),
          bgColor: Color(0xFF1F1F28),
        ),
      );
      final percent = totalSpent > 0 ? (entry.value / totalSpent) : 0.0;
      final colorHex = cat.color
          .toARGB32()
          .toRadixString(16)
          .padLeft(8, '0')
          .substring(2);
      categoryBreakdown.add({
        'name': cat.name,
        'amount': formatCurrency(entry.value, currency),
        'percent': percent,
        'color': colorHex,
      });
    }

    await WidgetService.updateCategoryWidget(
      topCategories: categoryBreakdown,
      totalSpend: totalSpent,
      currencyCode: currency,
    );

    // 3. Personal Ledger Summary
    final activeEntries = await ledgerRepo.fetchAllActiveEntries(userId);
    final Map<String, double> perPersonNet = {};
    for (final entry in activeEntries) {
      final delta = entry.direction == LedgerDirection.owedToMe
          ? entry.amount
          : -entry.amount;
      perPersonNet[entry.personId] =
          (perPersonNet[entry.personId] ?? 0.0) + delta;
    }

    double totalReceive = 0.0;
    double totalPay = 0.0;
    for (final net in perPersonNet.values) {
      if (net > 0) {
        totalReceive += net;
      } else if (net < 0) {
        totalPay += net.abs();
      }
    }

    await WidgetService.updateLedgerWidget(
      netBalance: totalReceive - totalPay,
      youllGet: totalReceive,
      youOwe: totalPay,
      currencyCode: currency,
    );
  } catch (_) {
    // Non-critical widget refresh failure
  }
}
