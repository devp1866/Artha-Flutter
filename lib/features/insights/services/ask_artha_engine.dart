import 'package:intl/intl.dart';

import '../../../core/categories/app_categories.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../analytics/models/budget.dart';
import '../../expenses/models/expense.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../settings/models/recurring_expense.dart';
import '../../subscriptions/models/subscription.dart';
import '../models/insight_data.dart';

const String kAskArthaGuardrailWarning =
    'Caution: Ask Artha only answers direct questions about your tracked '
    'expenses, budgets, categories, subscriptions, recurring bills, forecast, '
    'and ledger balances. Vague prompts and unrelated or investment/general '
    'questions are blocked.\n\n'
    'Try asking:\n'
    '• "How much did I spend this month?"\n'
    '• "Which category is my top spend?"\n'
    '• "How much budget is left?"';

class GuardrailVerdict {
  final bool allowed;
  final String? warningMessage;

  const GuardrailVerdict.allowed()
      : allowed = true,
        warningMessage = null;

  const GuardrailVerdict.blocked(this.warningMessage) : allowed = false;
}

class AskArthaResolution {
  final bool isGuardrailBlocked;
  final String text;
  final Map<String, dynamic> anonymizedMetrics;
  final bool allowGeminiEnrichment;

  const AskArthaResolution({
    required this.isGuardrailBlocked,
    required this.text,
    this.anonymizedMetrics = const {},
    this.allowGeminiEnrichment = false,
  });
}

/// Deterministic pre-filter preventing vague prompts, unrelated trivia, and
/// out-of-scope requests from burning Gemini quota or producing off-topic answers.
abstract final class AskArthaGuardrail {
  static final Set<String> _vagueSoloWords = {
    'hi',
    'hii',
    'hello',
    'hey',
    'yo',
    'ok',
    'okay',
    'yes',
    'no',
    'help',
    'test',
    'testing',
    'why',
    'what',
    'who',
    'when',
    'where',
    'how',
    'hmm',
    'thanks',
    'thank',
    'lol',
    'abc',
    'asdf',
  };

  static final List<String> _offTopicPatterns = [
    'weather',
    'temperature',
    'forecast weather',
    'rain today',
    'cricket',
    'football',
    'soccer',
    'match score',
    'poem',
    'story',
    'joke',
    'riddle',
    'song',
    'lyrics',
    'movie',
    'recipe',
    'cook ',
    'homework',
    'essay',
    'write code',
    'python',
    'javascript',
    'java ',
    'c++',
    'html',
    'sql query',
    'debug ',
    'capital of',
    'president of',
    'prime minister',
    'translate ',
    'bitcoin',
    'crypto',
    'dogecoin',
    'stock market',
    'stock pick',
    'share price',
    'nifty',
    'sensex',
    'should i buy',
    'should i invest',
    'mutual fund recommend',
    'diagnose',
    'medicine',
    'symptom',
    'legal advice',
    'divorce',
    'lawsuit',
    'horoscope',
    'astrology',
    'meaning of life',
  ];

  static final Set<String> _financeKeywords = {
    'spend',
    'spent',
    'spending',
    'expense',
    'expenses',
    'cost',
    'costs',
    'paid',
    'pay',
    'budget',
    'budgets',
    'limit',
    'left',
    'remaining',
    'overbudget',
    'overspent',
    'category',
    'categories',
    'top',
    'highest',
    'biggest',
    'largest',
    'most',
    'lowest',
    'compare',
    'comparison',
    'difference',
    'delta',
    'month',
    'monthly',
    'week',
    'weekly',
    'today',
    'yesterday',
    'year',
    'yearly',
    'annual',
    'average',
    'avg',
    'daily',
    'forecast',
    'project',
    'projected',
    'pace',
    'subscription',
    'subscriptions',
    'sub',
    'subs',
    'recurring',
    'renewal',
    'renews',
    'upcoming',
    'bill',
    'bills',
    'emi',
    'rent',
    'ledger',
    'owe',
    'owes',
    'owed',
    'lent',
    'lend',
    'borrowed',
    'borrow',
    'split',
    'splits',
    'settle',
    'balance',
    'balances',
    'health',
    'score',
    'streak',
    'save',
    'saving',
    'savings',
    'cut',
    'reduce',
    'trend',
    'transaction',
    'transactions',
    'total',
    'summary',
    'money',
    'rupees',
    'dollars',
    'inr',
    'usd',
    'jan',
    'january',
    'feb',
    'february',
    'mar',
    'march',
    'apr',
    'april',
    'may',
    'jun',
    'june',
    'jul',
    'july',
    'aug',
    'august',
    'sep',
    'september',
    'oct',
    'october',
    'nov',
    'november',
    'dec',
    'december',
  };

  static GuardrailVerdict evaluate(
    String rawQuery, {
    List<AppCategory> categories = const [],
    List<PersonBalance> ledgerPeople = const [],
  }) {
    final trimmed = rawQuery.trim();
    if (trimmed.length < 3) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    final lower = trimmed.toLowerCase();
    final tokens = lower
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    if (tokens.isEmpty) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    if (tokens.length == 1 && _vagueSoloWords.contains(tokens.first)) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    // Immediate block for clearly uncorrelated or regulated/investment topics
    if (_offTopicPatterns.any(lower.contains)) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    final hasFinanceKeyword = tokens.any(_financeKeywords.contains) ||
        lower.contains('how much') ||
        lower.contains('on track') ||
        lower.contains('over budget') ||
        lower.contains('where did');

    final matchesCategory = categories.any(
      (c) =>
          c.name.toLowerCase() != 'other' &&
          lower.contains(c.name.toLowerCase()),
    );

    final matchesLedgerPerson = ledgerPeople.any(
      (pb) =>
          pb.person.name.trim().length >= 3 &&
          lower.contains(pb.person.name.trim().toLowerCase()),
    );

    if (!hasFinanceKeyword && !matchesCategory && !matchesLedgerPerson) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    // Reject ultra-vague 1-token queries even if it's a bare noun without context unless clear
    if (tokens.length < 2 &&
        !{
          'summary',
          'budget',
          'budgets',
          'forecast',
          'subscriptions',
          'recurring',
          'ledger',
          'health',
          'today',
          'trends',
        }.contains(tokens.first)) {
      return const GuardrailVerdict.blocked(kAskArthaGuardrailWarning);
    }

    return const GuardrailVerdict.allowed();
  }
}

/// Computes exact financial answers locally on-device across expenses, budgets,
/// subscriptions, recurring bills, insights/health, and personal ledger splits.
abstract final class AskArthaSolver {
  static AskArthaResolution solve({
    required String query,
    required DateTime referenceMonth,
    required List<Expense> allExpenses,
    required List<Budget> budgets,
    required List<Subscription> subscriptions,
    required List<RecurringExpense> recurringExpenses,
    required List<PersonBalance> ledgerPeople,
    required List<AppCategory> categories,
    required InsightData insight,
    required String currencyCode,
    DateTime? nowOverride,
  }) {
    final verdict = AskArthaGuardrail.evaluate(
      query,
      categories: categories,
      ledgerPeople: ledgerPeople,
    );
    if (!verdict.allowed) {
      return AskArthaResolution(
        isGuardrailBlocked: true,
        text: verdict.warningMessage ?? kAskArthaGuardrailWarning,
      );
    }

    final lower = query.toLowerCase();
    final now = nowOverride ?? DateTime.now();
    final catMap = {for (final c in categories) c.id: c.name};
    String catNameFor(String id) =>
        catMap[id] ?? AppCategories.byId(id).name;

    // 1. Check Ledger / Split balance questions (kept 100% on-device for privacy)
    final matchedPerson = ledgerPeople
        .where(
          (pb) =>
              pb.person.name.trim().length >= 3 &&
              lower.contains(pb.person.name.trim().toLowerCase()),
        )
        .firstOrNull;
    final isLedgerQuery = matchedPerson != null ||
        lower.contains('ledger') ||
        lower.contains('owe') ||
        lower.contains('owed') ||
        lower.contains('lent') ||
        lower.contains('borrowed') ||
        lower.contains('split');

    if (isLedgerQuery) {
      return _solveLedger(
        matchedPerson: matchedPerson,
        ledgerPeople: ledgerPeople,
        currencyCode: currencyCode,
      );
    }

    // Determine target date scope (default = referenceMonth)
    final scope = _resolvePeriodScope(lower, referenceMonth, now);
    final periodExpenses = allExpenses
        .where(
          (e) =>
              !e.date.isBefore(scope.start) && !e.date.isAfter(scope.end),
        )
        .toList();

    // 2. Budgets
    if (lower.contains('budget') ||
        lower.contains('limit') ||
        lower.contains('left') ||
        lower.contains('remaining') ||
        lower.contains('overspent')) {
      return _solveBudget(
        referenceMonth: referenceMonth,
        allExpenses: allExpenses,
        budgets: budgets,
        catNameFor: catNameFor,
        currencyCode: currencyCode,
        now: now,
      );
    }

    // 3. Subscriptions & Recurring Bills (check unambiguous tokens before generic 'bills' category)
    final isSubscriptionIntent = lower.contains('sub') ||
        lower.contains('recurring') ||
        lower.contains('renewal') ||
        lower.contains('upcoming') ||
        lower.contains('emi');
    if (isSubscriptionIntent) {
      return _solveSubscriptionsAndRecurring(
        subscriptions: subscriptions,
        recurringExpenses: recurringExpenses,
        currencyCode: currencyCode,
        now: now,
      );
    }

    // 4. Health Score / Forecast / Pace / Save
    if (lower.contains('health') ||
        lower.contains('score') ||
        lower.contains('forecast') ||
        lower.contains('project') ||
        lower.contains('pace') ||
        lower.contains('save') ||
        lower.contains('cut') ||
        lower.contains('reduce')) {
      return _solveHealthAndForecast(
        insight: insight,
        currencyCode: currencyCode,
        monthLabel: DateFormat('MMM yyyy').format(referenceMonth),
      );
    }

    // 5. Check Specific Category or Merchant Query
    final matchedCat = categories
        .where(
          (c) =>
              c.name.toLowerCase() != 'other' &&
              lower.contains(c.name.toLowerCase()),
        )
        .firstOrNull;
    if (matchedCat != null) {
      return _solveCategoryLookup(
        category: matchedCat,
        scopeLabel: scope.label,
        periodExpenses: periodExpenses,
        currencyCode: currencyCode,
      );
    }

    // Check merchant/note keyword if asking "on X" / "at X" / "for X"
    final merchantKeyword = _extractEntityKeyword(lower);
    if (merchantKeyword != null) {
      final hits = periodExpenses
          .where(
            (e) => (e.note ?? '').toLowerCase().contains(merchantKeyword),
          )
          .toList();
      if (hits.isNotEmpty) {
        final sum = Money.sum(hits.map((e) => e.amount));
        final avg = sum.divideByInt(hits.length);
        return AskArthaResolution(
          isGuardrailBlocked: false,
          text:
              'You spent ${formatCurrency(sum, currencyCode)} matching "$merchantKeyword" (${scope.label}) across ${hits.length} transaction${hits.length == 1 ? '' : 's'} (avg ${formatCurrency(avg, currencyCode)}).',
          anonymizedMetrics: {
            'intent': 'merchant_lookup',
            'period': scope.label,
            'matchCount': hits.length,
            'total': sum.toChartDouble(),
            'average': avg.toChartDouble(),
          },
          allowGeminiEnrichment: true,
        );
      }
    }

    if (lower.contains('bill')) {
      return _solveSubscriptionsAndRecurring(
        subscriptions: subscriptions,
        recurringExpenses: recurringExpenses,
        currencyCode: currencyCode,
        now: now,
      );
    }

    // 6. Top Category / General Period Summary / Comparison
    return _solvePeriodSummary(
      scope: scope,
      periodExpenses: periodExpenses,
      allExpenses: allExpenses,
      catNameFor: catNameFor,
      insight: insight,
      currencyCode: currencyCode,
    );
  }

  static AskArthaResolution _solveLedger({
    required PersonBalance? matchedPerson,
    required List<PersonBalance> ledgerPeople,
    required String currencyCode,
  }) {
    if (matchedPerson != null) {
      final bal = matchedPerson.netBalance;
      final status = bal.isPositive
          ? '${matchedPerson.person.name} owes you ${formatCurrency(bal, currencyCode)}.'
          : bal.isNegative
              ? 'You owe ${matchedPerson.person.name} ${formatCurrency(bal.abs(), currencyCode)}.'
              : 'You and ${matchedPerson.person.name} are completely settled.';
      return AskArthaResolution(
        isGuardrailBlocked: false,
        text: status,
        allowGeminiEnrichment: false, // Keep contact names 100% private
      );
    }

    final owedToYou = Money.sum(
      ledgerPeople.where((p) => p.netBalance.isPositive).map((p) => p.netBalance),
    );
    final youOwe = Money.sum(
      ledgerPeople
          .where((p) => p.netBalance.isNegative)
          .map((p) => p.netBalance.abs()),
    );
    final activeCount = ledgerPeople.where((p) => !p.netBalance.isZero).length;

    if (activeCount == 0) {
      return const AskArthaResolution(
        isGuardrailBlocked: false,
        text: 'All personal ledger balances are currently settled.',
        allowGeminiEnrichment: false,
      );
    }

    final net = owedToYou - youOwe;
    final netLabel = !net.isNegative
        ? '+${formatCurrency(net, currencyCode)} net receivable'
        : '-${formatCurrency(net.abs(), currencyCode)} net payable';

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text:
          'They owe you: ${formatCurrency(owedToYou, currencyCode)}\n'
          'You owe: ${formatCurrency(youOwe, currencyCode)}\n'
          'Net across $activeCount active contact${activeCount == 1 ? '' : 's'}: $netLabel.',
      allowGeminiEnrichment: false,
    );
  }

  static AskArthaResolution _solveCategoryLookup({
    required AppCategory category,
    required String scopeLabel,
    required List<Expense> periodExpenses,
    required String currencyCode,
  }) {
    final matching = periodExpenses
        .where((e) => e.categoryId == category.id)
        .toList();
    if (matching.isEmpty) {
      return AskArthaResolution(
        isGuardrailBlocked: false,
        text: 'Zero expenses logged under ${category.name} for $scopeLabel.',
        anonymizedMetrics: {
          'intent': 'category_lookup',
          'category': category.name,
          'period': scopeLabel,
          'total': 0,
          'count': 0,
        },
        allowGeminiEnrichment: true,
      );
    }

    final total = Money.sum(matching.map((e) => e.amount));
    final periodTotal = Money.sum(periodExpenses.map((e) => e.amount));
    final sharePct = periodTotal.isPositive ? total.ratioTo(periodTotal) * 100 : 0.0;
    matching.sort((a, b) => b.amount.compareTo(a.amount));
    final maxItem = matching.first;

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text:
          '${category.name} ($scopeLabel): ${formatCurrency(total, currencyCode)} across ${matching.length} entries '
          '(${sharePct.toStringAsFixed(0)}% of period spend).\n'
          'Largest single entry: ${formatCurrency(maxItem.amount, currencyCode)}.',
      anonymizedMetrics: {
        'intent': 'category_lookup',
        'category': category.name,
        'period': scopeLabel,
        'total': total.toChartDouble(),
        'sharePct': sharePct.round(),
        'count': matching.length,
        'largest': maxItem.amount.toChartDouble(),
      },
      allowGeminiEnrichment: true,
    );
  }

  static AskArthaResolution _solveBudget({
    required DateTime referenceMonth,
    required List<Expense> allExpenses,
    required List<Budget> budgets,
    required String Function(String id) catNameFor,
    required String currencyCode,
    required DateTime now,
  }) {
    final monthExpenses = allExpenses
        .where(
          (e) =>
              e.date.year == referenceMonth.year &&
              e.date.month == referenceMonth.month,
        )
        .toList();
    final monthTotal = Money.sum(monthExpenses.map((e) => e.amount));

    final overallBudget = Money.sum(
      budgets
          .where(
            (b) =>
                b.year == referenceMonth.year &&
                b.month == referenceMonth.month &&
                b.categoryId == null,
          )
          .map((b) => b.amount),
    );

    final catBudgets = budgets.where(
      (b) =>
          b.year == referenceMonth.year &&
          b.month == referenceMonth.month &&
          b.categoryId != null,
    );

    if (!overallBudget.isPositive && catBudgets.isEmpty) {
      return AskArthaResolution(
        isGuardrailBlocked: false,
        text:
            'No budgets are configured for ${DateFormat('MMM yyyy').format(referenceMonth)}. '
            'Spent so far: ${formatCurrency(monthTotal, currencyCode)}. Set a monthly cap in Budgets to track headroom.',
        anonymizedMetrics: {
          'intent': 'budget_status',
          'hasBudget': false,
          'spent': monthTotal.toChartDouble(),
        },
        allowGeminiEnrichment: true,
      );
    }

    final catTotals = <String, Money>{};
    for (final e in monthExpenses) {
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? Money.zero) + e.amount;
    }

    final overCategories = <String>[];
    for (final b in catBudgets) {
      final used = catTotals[b.categoryId!] ?? Money.zero;
      if (used > b.amount && b.amount.isPositive) {
        overCategories.add(
          '${catNameFor(b.categoryId!)} (+${formatCurrency(used - b.amount, currencyCode)})',
        );
      }
    }

    final buffer = StringBuffer();
    Money? remaining;
    if (overallBudget.isPositive) {
      remaining = overallBudget - monthTotal;
      final pctUsed = monthTotal.ratioTo(overallBudget) * 100;
      if (!remaining.isNegative) {
        final daysInMonth =
            DateTime(referenceMonth.year, referenceMonth.month + 1, 0).day;
        final daysLeft = (referenceMonth.year == now.year &&
                referenceMonth.month == now.month)
            ? (daysInMonth - now.day + 1).clamp(1, daysInMonth)
            : daysInMonth;
        final dailySafe = remaining.divideByInt(daysLeft);
        buffer.write(
          'Budget: ${formatCurrency(monthTotal, currencyCode)} of ${formatCurrency(overallBudget, currencyCode)} (${pctUsed.toStringAsFixed(0)}% used).\n'
          'Remaining: ${formatCurrency(remaining, currencyCode)} (~${formatCurrency(dailySafe, currencyCode)}/day over $daysLeft d).',
        );
      } else {
        buffer.write(
          'Over overall budget by ${formatCurrency(remaining.abs(), currencyCode)} '
          '(${formatCurrency(monthTotal, currencyCode)} spent vs ${formatCurrency(overallBudget, currencyCode)} limit).',
        );
      }
    } else {
      buffer.write(
        'Monthly spend so far: ${formatCurrency(monthTotal, currencyCode)}.',
      );
    }

    if (overCategories.isNotEmpty) {
      buffer.write('\nOver limit: ${overCategories.join(', ')}.');
    }

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text: buffer.toString(),
      anonymizedMetrics: {
        'intent': 'budget_status',
        'spent': monthTotal.toChartDouble(),
        'overallBudget': overallBudget.toChartDouble(),
        'remaining': remaining?.toChartDouble(),
        'overCategoriesCount': overCategories.length,
      },
      allowGeminiEnrichment: true,
    );
  }

  static AskArthaResolution _solveSubscriptionsAndRecurring({
    required List<Subscription> subscriptions,
    required List<RecurringExpense> recurringExpenses,
    required String currencyCode,
    required DateTime now,
  }) {
    final activeSubs = subscriptions.where((s) => s.isActive).toList();
    final activeRec = recurringExpenses.where((r) => r.isActive).toList();

    final subMonthly = Money.sum(activeSubs.map((sub) => sub.monthlyCost));
    final recMonthly = Money.sum(
      activeRec.map((r) => r.frequency == 'yearly' ? r.amount.divideByInt(12) : r.amount),
    );
    final totalFixedMonthly = subMonthly + recMonthly;

    final today = DateTime(now.year, now.month, now.day);
    final upcomingCount = activeSubs.where((s) {
      final d = DateTime(
        s.nextRenewalDate.year,
        s.nextRenewalDate.month,
        s.nextRenewalDate.day,
      );
      final diff = d.difference(today).inDays;
      return diff >= 0 && diff <= 7;
    }).length;

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text:
          'Active commitments: ${activeSubs.length} subscription${activeSubs.length == 1 ? '' : 's'} '
          '(${formatCurrency(subMonthly, currencyCode)}/mo) + ${activeRec.length} recurring bill${activeRec.length == 1 ? '' : 's'} '
          '(${formatCurrency(recMonthly, currencyCode)}/mo).\n'
          'Combined fixed load: ${formatCurrency(totalFixedMonthly, currencyCode)}/mo'
          '${upcomingCount > 0 ? ' • $upcomingCount renewal${upcomingCount == 1 ? '' : 's'} due within 7 days.' : '.'}',
      anonymizedMetrics: {
        'intent': 'recurring_summary',
        'activeSubs': activeSubs.length,
        'activeRecurring': activeRec.length,
        'subMonthly': subMonthly.toChartDouble(),
        'recMonthly': recMonthly.toChartDouble(),
        'upcoming7Days': upcomingCount,
      },
      allowGeminiEnrichment: true,
    );
  }

  static AskArthaResolution _solveHealthAndForecast({
    required InsightData insight,
    required String currencyCode,
    required String monthLabel,
  }) {
    final breakdown = insight.healthBreakdown;
    final factors = <({String label, double score})>[
      (label: 'budget adherence', score: breakdown.budgetAdherence),
      (label: 'logging consistency', score: breakdown.loggingConsistency),
      (label: 'spend stability', score: breakdown.spendConsistency),
      (label: 'monthly trend', score: breakdown.monthlyTrend),
    ]..sort((a, b) => a.score.compareTo(b.score));
    final weakest = factors.first;

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text:
          'Health Score ($monthLabel): ${insight.healthScore}/100 (Grade ${breakdown.grade}). '
          'Projected month-end spend: ${formatCurrency(insight.forecast.projectedMonthTotal, currencyCode)} '
          '(${insight.forecast.onTrack ? 'on track vs 3-mo pace' : 'above 3-mo pace'}).\n'
          'Lowest factor: ${weakest.label} (${weakest.score.toStringAsFixed(0)}/100).',
      anonymizedMetrics: {
        'intent': 'health_forecast',
        'healthScore': insight.healthScore,
        'projectedTotal': insight.forecast.projectedMonthTotal.toChartDouble(),
        'onTrack': insight.forecast.onTrack,
        'weakestFactor': weakest.label,
        'weakestFactorScore': weakest.score.round(),
      },
      allowGeminiEnrichment: true,
    );
  }

  static AskArthaResolution _solvePeriodSummary({
    required _PeriodScope scope,
    required List<Expense> periodExpenses,
    required List<Expense> allExpenses,
    required String Function(String id) catNameFor,
    required InsightData insight,
    required String currencyCode,
  }) {
    if (periodExpenses.isEmpty) {
      return AskArthaResolution(
        isGuardrailBlocked: false,
        text: 'No expenses logged for ${scope.label}.',
        anonymizedMetrics: {
          'intent': 'period_summary',
          'period': scope.label,
          'total': 0,
        },
        allowGeminiEnrichment: false,
      );
    }

    final total = Money.sum(periodExpenses.map((e) => e.amount));
    final byCat = <String, Money>{};
    for (final e in periodExpenses) {
      byCat[e.categoryId] = (byCat[e.categoryId] ?? Money.zero) + e.amount;
    }
    final rankedCats = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topSummary = rankedCats.take(3).map((e) {
      final pct = total.isPositive
          ? (e.value.ratioTo(total) * 100).toStringAsFixed(0)
          : '0';
      return '${catNameFor(e.key)} ${formatCurrency(e.value, currencyCode)} ($pct%)';
    }).join(' • ');

    final prevTotal = Money.sum(
      allExpenses
          .where(
            (e) =>
                !e.date.isBefore(scope.prevStart) &&
                !e.date.isAfter(scope.prevEnd),
          )
          .map((e) => e.amount),
    );

    String deltaStr = '';
    if (prevTotal.isPositive && scope.hasComparison) {
      final diffPct = (total - prevTotal).ratioTo(prevTotal) * 100;
      deltaStr =
          ' (${diffPct >= 0 ? '+' : ''}${diffPct.toStringAsFixed(0)}% vs prior period)';
    }

    return AskArthaResolution(
      isGuardrailBlocked: false,
      text:
          '${scope.label}: ${formatCurrency(total, currencyCode)} across ${periodExpenses.length} transactions$deltaStr.\n'
          'Top spend: $topSummary.',
      anonymizedMetrics: {
        'intent': 'period_summary',
        'period': scope.label,
        'total': total.toChartDouble(),
        'count': periodExpenses.length,
        'topCategory':
            rankedCats.isNotEmpty ? catNameFor(rankedCats.first.key) : 'General',
        'topCategoryAmount':
            rankedCats.isNotEmpty ? rankedCats.first.value.toChartDouble() : 0.0,
        'previousTotal': prevTotal.toChartDouble(),
        'healthScore': insight.healthScore,
      },
      allowGeminiEnrichment: true,
    );
  }

  static _PeriodScope _resolvePeriodScope(
    String lower,
    DateTime referenceMonth,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    if (lower.contains('today')) {
      return _PeriodScope(
        label: 'Today',
        start: today,
        end: DateTime(now.year, now.month, now.day, 23, 59, 59),
        prevStart: today.subtract(const Duration(days: 1)),
        prevEnd: DateTime(now.year, now.month, now.day - 1, 23, 59, 59),
        hasComparison: true,
      );
    }
    if (lower.contains('yesterday')) {
      final yest = today.subtract(const Duration(days: 1));
      final prev = today.subtract(const Duration(days: 2));
      return _PeriodScope(
        label: 'Yesterday',
        start: yest,
        end: DateTime(yest.year, yest.month, yest.day, 23, 59, 59),
        prevStart: prev,
        prevEnd: DateTime(prev.year, prev.month, prev.day, 23, 59, 59),
        hasComparison: true,
      );
    }
    if (lower.contains('this week') || lower.contains('last 7 days')) {
      final start = today.subtract(const Duration(days: 6));
      final prevStart = start.subtract(const Duration(days: 7));
      final prevEnd = start.subtract(const Duration(seconds: 1));
      return _PeriodScope(
        label: 'Last 7 Days',
        start: start,
        end: DateTime(now.year, now.month, now.day, 23, 59, 59),
        prevStart: prevStart,
        prevEnd: prevEnd,
        hasComparison: true,
      );
    }
    if (lower.contains('last month') || lower.contains('previous month')) {
      final mStart = DateTime(now.year, now.month - 1, 1);
      final mEnd = DateTime(now.year, now.month, 0, 23, 59, 59);
      final pStart = DateTime(now.year, now.month - 2, 1);
      final pEnd = DateTime(now.year, now.month - 1, 0, 23, 59, 59);
      return _PeriodScope(
        label: DateFormat('MMMM yyyy').format(mStart),
        start: mStart,
        end: mEnd,
        prevStart: pStart,
        prevEnd: pEnd,
        hasComparison: true,
      );
    }
    if (lower.contains('this year') || lower.contains('ytd')) {
      return _PeriodScope(
        label: '${now.year} YTD',
        start: DateTime(now.year, 1, 1),
        end: DateTime(now.year, now.month, now.day, 23, 59, 59),
        prevStart: DateTime(now.year - 1, 1, 1),
        prevEnd: DateTime(now.year - 1, now.month, now.day, 23, 59, 59),
        hasComparison: true,
      );
    }

    // Explicit month name e.g. "in October" / "oct"
    const monthNames = {
      'january': 1,
      'jan': 1,
      'february': 2,
      'feb': 2,
      'march': 3,
      'mar': 3,
      'april': 4,
      'apr': 4,
      'may': 5,
      'june': 6,
      'jun': 6,
      'july': 7,
      'jul': 7,
      'august': 8,
      'aug': 8,
      'september': 9,
      'sep': 9,
      'sept': 9,
      'october': 10,
      'oct': 10,
      'november': 11,
      'nov': 11,
      'december': 12,
      'dec': 12,
    };
    for (final entry in monthNames.entries) {
      if (RegExp(r'\b' + entry.key + r'\b').hasMatch(lower)) {
        final targetYear =
            entry.value > now.month ? now.year - 1 : now.year;
        final mStart = DateTime(targetYear, entry.value, 1);
        final mEnd = DateTime(targetYear, entry.value + 1, 0, 23, 59, 59);
        final pStart = DateTime(targetYear, entry.value - 1, 1);
        final pEnd = DateTime(targetYear, entry.value, 0, 23, 59, 59);
        return _PeriodScope(
          label: DateFormat('MMMM yyyy').format(mStart),
          start: mStart,
          end: mEnd,
          prevStart: pStart,
          prevEnd: pEnd,
          hasComparison: true,
        );
      }
    }

    // Default: active referenceMonth
    final mStart = DateTime(referenceMonth.year, referenceMonth.month, 1);
    final mEnd =
        DateTime(referenceMonth.year, referenceMonth.month + 1, 0, 23, 59, 59);
    final pStart = DateTime(referenceMonth.year, referenceMonth.month - 1, 1);
    final pEnd =
        DateTime(referenceMonth.year, referenceMonth.month, 0, 23, 59, 59);
    return _PeriodScope(
      label: DateFormat('MMMM yyyy').format(mStart),
      start: mStart,
      end: mEnd,
      prevStart: pStart,
      prevEnd: pEnd,
      hasComparison: true,
    );
  }

  static String? _extractEntityKeyword(String lower) {
    final m = RegExp(
      r'(?:on|at|for|with|merchant)\s+([a-z0-9]{3,20})',
    ).firstMatch(lower);
    if (m == null) return null;
    final candidate = m.group(1)!;
    const stopWords = {
      'this',
      'last',
      'next',
      'month',
      'week',
      'today',
      'yesterday',
      'year',
      'average',
      'total',
      'all',
      'the',
      'track',
    };
    if (stopWords.contains(candidate)) return null;
    return candidate;
  }
}

class _PeriodScope {
  final String label;
  final DateTime start;
  final DateTime end;
  final DateTime prevStart;
  final DateTime prevEnd;
  final bool hasComparison;

  const _PeriodScope({
    required this.label,
    required this.start,
    required this.end,
    required this.prevStart,
    required this.prevEnd,
    required this.hasComparison,
  });
}
