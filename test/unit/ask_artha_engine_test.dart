import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/categories/app_categories.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/analytics/models/budget.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/insights/models/insight_data.dart';
import 'package:artha/features/insights/services/ask_artha_engine.dart';
import 'package:artha/features/ledger/models/ledger_person.dart';
import 'package:artha/features/ledger/providers/ledger_provider.dart';
import 'package:artha/features/settings/models/recurring_expense.dart';
import 'package:artha/features/subscriptions/models/subscription.dart';

void main() {
  final nov2026 = DateTime(2026, 11, 1);
  final fixedNow = DateTime(2026, 11, 20, 14);

  final sampleInsight = InsightData(
    userId: 'u1',
    month: nov2026,
    healthScore: 82,
    healthBreakdown: const HealthBreakdown(
      budgetAdherence: 92,
      loggingConsistency: 70,
      spendConsistency: 85,
      monthlyTrend: 80,
      grade: 'A',
      summary: 'Good balance',
    ),
    spendingPatterns: const SpendingPatterns(
      highestSpendingDayOfWeek: 6,
      perDayAverages: {'6': Money.fromMinorUnits(60000)},
      mostFrequentCategoryId: 'food',
      averageExpenseAmount: Money.fromMinorUnits(35000),
      totalTransactionCount: 4,
    ),
    forecast: const Forecast(
      projectedMonthTotal: Money.fromMinorUnits(1500000),
      trailing3MonthAverageDailyRate: Money.fromMinorUnits(45000),
      onTrack: true,
      subscriptionCost: Money.fromMinorUnits(114900),
    ),
    monthComparison: const MonthComparison(
      currentTotal: Money.fromMinorUnits(720000),
      previousTotal: Money.fromMinorUnits(600000),
      percentageChange: 20,
      categoryBreakdown: [],
    ),
  );

  final expenses = [
    Expense(
      id: '1',
      userId: 'u1',
      categoryId: 'food',
      amount: Money.fromMajor(1200),
      date: DateTime(2026, 11, 5),
      note: 'Swiggy Dinner',
      createdAt: DateTime(2026, 11, 5),
    ),
    Expense(
      id: '2',
      userId: 'u1',
      categoryId: 'transport',
      amount: Money.fromMajor(3000),
      date: DateTime(2026, 11, 10),
      note: 'Uber Airport',
      createdAt: DateTime(2026, 11, 10),
    ),
    Expense(
      id: '3',
      userId: 'u1',
      categoryId: 'food',
      amount: Money.fromMajor(800),
      date: DateTime(2026, 11, 18),
      note: 'Swiggy Lunch',
      createdAt: DateTime(2026, 11, 18),
    ),
    Expense(
      id: '4',
      userId: 'u1',
      categoryId: 'food',
      amount: Money.fromMajor(4000),
      date: DateTime(2026, 10, 12),
      note: 'Grocery',
      createdAt: DateTime(2026, 10, 12),
    ),
  ];

  final budgets = [
    const Budget(
      id: 'b1',
      userId: 'u1',
      year: 2026,
      month: 11,
      categoryId: null,
      amount: Money.fromMinorUnits(1000000),
    ),
  ];

  final subs = [
    Subscription(
      id: 's1',
      userId: 'u1',
      name: 'Netflix',
      amount: Money.fromMajor(649),
      categoryId: 'entertainment',
      billingCycle: 'monthly',
      nextRenewalDate: DateTime(2026, 11, 24),
      isActive: true,
    ),
    Subscription(
      id: 's2',
      userId: 'u1',
      name: 'Old Gym',
      amount: Money.fromMajor(2000),
      categoryId: 'health',
      billingCycle: 'monthly',
      nextRenewalDate: DateTime(2026, 12, 1),
      isActive: false,
    ),
  ];

  final recurring = [
    RecurringExpense(
      id: 'r1',
      userId: 'u1',
      name: 'Wifi',
      amount: Money.fromMajor(999),
      frequency: 'monthly',
      nextDate: DateTime(2026, 12, 1),
      isActive: true,
      createdAt: DateTime(2026, 11, 1),
    ),
  ];

  final ledgerPeople = [
    PersonBalance(
      person: LedgerPerson(
        id: 'p1',
        userId: 'u1',
        name: 'Kabir',
        createdAt: DateTime(2026, 10, 1),
      ),
      netBalance: Money.fromMajor(1500),
    ),
  ];

  group('AskArthaGuardrail - Rejects Vague & Uncorrelated Prompts', () {
    test('returns fixed warning for empty, single greetings, trivia, and stock advice', () {
      for (final badPrompt in [
        '',
        'hi',
        'help',
        'What is the weather in Delhi today?',
        'Write Python code to sort a list',
        'Should I buy bitcoin right now?',
        'Tell me a funny joke',
        'What is the capital of France?',
      ]) {
        final res = AskArthaSolver.solve(
          query: badPrompt,
          referenceMonth: nov2026,
          allExpenses: expenses,
          budgets: budgets,
          subscriptions: subs,
          recurringExpenses: recurring,
          ledgerPeople: ledgerPeople,
          categories: AppCategories.all,
          insight: sampleInsight,
          currencyCode: 'INR',
          nowOverride: fixedNow,
        );
        expect(res.isGuardrailBlocked, isTrue, reason: 'Should block: $badPrompt');
        expect(res.text, kAskArthaGuardrailWarning);
        expect(res.allowGeminiEnrichment, isFalse);
      }
    });
  });

  group('AskArthaSolver - Deterministic Financial Calculations', () {
    test('solves monthly spend & top categories', () {
      final res = AskArthaSolver.solve(
        query: 'Where did my money go this month?',
        referenceMonth: nov2026,
        allExpenses: expenses,
        budgets: budgets,
        subscriptions: subs,
        recurringExpenses: recurring,
        ledgerPeople: ledgerPeople,
        categories: AppCategories.all,
        insight: sampleInsight,
        currencyCode: 'INR',
        nowOverride: fixedNow,
      );
      expect(res.isGuardrailBlocked, isFalse);
      expect(res.text, contains('5,000'));
      expect(res.text, contains('3 transactions'));
      expect(res.allowGeminiEnrichment, isTrue);
    });

    test('solves merchant lookup from notes accurately', () {
      final res = AskArthaSolver.solve(
        query: 'How much did I spend on Swiggy this month?',
        referenceMonth: nov2026,
        allExpenses: expenses,
        budgets: budgets,
        subscriptions: subs,
        recurringExpenses: recurring,
        ledgerPeople: ledgerPeople,
        categories: AppCategories.all,
        insight: sampleInsight,
        currencyCode: 'INR',
        nowOverride: fixedNow,
      );
      expect(res.isGuardrailBlocked, isFalse);
      expect(res.text, contains('2,000'));
      expect(res.text, contains('2 transactions'));
    });

    test('solves budget remaining and daily allowance', () {
      final res = AskArthaSolver.solve(
        query: 'How much budget is left?',
        referenceMonth: nov2026,
        allExpenses: expenses,
        budgets: budgets,
        subscriptions: subs,
        recurringExpenses: recurring,
        ledgerPeople: ledgerPeople,
        categories: AppCategories.all,
        insight: sampleInsight,
        currencyCode: 'INR',
        nowOverride: fixedNow,
      );
      expect(res.isGuardrailBlocked, isFalse);
      expect(res.text, contains('50% used'));
      expect(res.text, contains('5,000'));
    });

    test('solves active subscriptions and upcoming bills excluding inactive', () {
      final res = AskArthaSolver.solve(
        query: 'What are my upcoming bills and subscriptions?',
        referenceMonth: nov2026,
        allExpenses: expenses,
        budgets: budgets,
        subscriptions: subs,
        recurringExpenses: recurring,
        ledgerPeople: ledgerPeople,
        categories: AppCategories.all,
        insight: sampleInsight,
        currencyCode: 'INR',
        nowOverride: fixedNow,
      );
      expect(res.isGuardrailBlocked, isFalse);
      expect(res.text, contains('1 subscription'));
      expect(res.text, contains('1 recurring bill'));
      expect(res.text, contains('1 renewal due within 7 days'));
    });

    test('keeps personal ledger queries strictly on-device without Gemini', () {
      final res = AskArthaSolver.solve(
        query: 'How much does Kabir owe me?',
        referenceMonth: nov2026,
        allExpenses: expenses,
        budgets: budgets,
        subscriptions: subs,
        recurringExpenses: recurring,
        ledgerPeople: ledgerPeople,
        categories: AppCategories.all,
        insight: sampleInsight,
        currencyCode: 'INR',
        nowOverride: fixedNow,
      );
      expect(res.isGuardrailBlocked, isFalse);
      expect(res.text, contains('Kabir owes you'));
      expect(res.text, contains('1,500'));
      expect(res.allowGeminiEnrichment, isFalse);
    });
  });
}
