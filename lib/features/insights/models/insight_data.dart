import '../../../core/utils/money.dart';

class InsightData {
  final String? id;
  final String userId;
  final DateTime month;
  final int healthScore;
  final HealthBreakdown healthBreakdown;
  final SpendingPatterns spendingPatterns;
  final Forecast forecast;
  final MonthComparison monthComparison;
  final DateTime? computedAt;

  const InsightData({
    this.id,
    required this.userId,
    required this.month,
    required this.healthScore,
    required this.healthBreakdown,
    required this.spendingPatterns,
    required this.forecast,
    required this.monthComparison,
    this.computedAt,
  });

  factory InsightData.fromMap(Map<String, dynamic> map) {
    return InsightData(
      id: map['id'] as String?,
      userId: map['user_id'] as String,
      month: DateTime.parse(map['month'] as String),
      healthScore: map['health_score'] as int,
      healthBreakdown: HealthBreakdown.fromMap(map['health_breakdown'] as Map<String, dynamic>),
      spendingPatterns: SpendingPatterns.fromMap(map['spending_patterns'] as Map<String, dynamic>),
      forecast: Forecast.fromMap(map['forecast'] as Map<String, dynamic>),
      monthComparison: MonthComparison.fromMap(map['month_comparison'] as Map<String, dynamic>),
      computedAt: map['computed_at'] != null ? DateTime.parse(map['computed_at'] as String) : null,
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'user_id': userId,
      'month': "${month.year}-${month.month.toString().padLeft(2, '0')}-01",
      'health_score': healthScore,
      'health_breakdown': healthBreakdown.toMap(),
      'spending_patterns': spendingPatterns.toMap(),
      'forecast': forecast.toMap(),
      'month_comparison': monthComparison.toMap(),
    };
  }
}

class HealthBreakdown {
  final double budgetAdherence;
  final double loggingConsistency;
  final double spendConsistency;
  final double monthlyTrend;
  final double budgetCoverage;
  final int streak;
  final String grade;
  final String summary;

  const HealthBreakdown({
    required this.budgetAdherence,
    required this.loggingConsistency,
    required this.spendConsistency,
    required this.monthlyTrend,
    this.budgetCoverage = 50.0,
    this.streak = 0,
    required this.grade,
    required this.summary,
  });

  factory HealthBreakdown.fromMap(Map<String, dynamic> map) {
    return HealthBreakdown(
      budgetAdherence: (map['budgetAdherence'] as num).toDouble(),
      loggingConsistency: (map['loggingConsistency'] as num).toDouble(),
      spendConsistency: (map['spendConsistency'] as num).toDouble(),
      monthlyTrend: (map['monthlyTrend'] as num).toDouble(),
      budgetCoverage: (map['budgetCoverage'] as num?)?.toDouble() ?? 50.0,
      streak: (map['streak'] as num?)?.toInt() ?? 0,
      grade: map['grade'] as String,
      summary: map['summary'] as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'budgetAdherence': budgetAdherence,
        'loggingConsistency': loggingConsistency,
        'spendConsistency': spendConsistency,
        'monthlyTrend': monthlyTrend,
        'budgetCoverage': budgetCoverage,
        'streak': streak,
        'grade': grade,
        'summary': summary,
      };
}

class SpendingPatterns {
  final int highestSpendingDayOfWeek; // 1 = Monday, 7 = Sunday
  final Map<String, Money> perDayAverages;
  final String? mostFrequentCategoryId;
  final Money averageExpenseAmount;
  final int totalTransactionCount;

  const SpendingPatterns({
    required this.highestSpendingDayOfWeek,
    required this.perDayAverages,
    this.mostFrequentCategoryId,
    required this.averageExpenseAmount,
    required this.totalTransactionCount,
  });

  factory SpendingPatterns.fromMap(Map<String, dynamic> map) {
    final paiseMap = map['perDayAveragesPaise'] as Map?;
    final legacyMap = map['perDayAverages'] as Map?;
    final Map<String, Money> parsedPerDay = {};
    if (paiseMap != null) {
      paiseMap.forEach((k, v) {
        parsedPerDay[k.toString()] = Money.fromMinorUnits((v as num).toInt());
      });
    } else if (legacyMap != null) {
      legacyMap.forEach((k, v) {
        parsedPerDay[k.toString()] = Money.tryFromSupabase(v) ?? Money.zero;
      });
    }

    return SpendingPatterns(
      highestSpendingDayOfWeek: map['highestSpendingDayOfWeek'] as int,
      perDayAverages: parsedPerDay,
      mostFrequentCategoryId: map['mostFrequentCategoryId'] as String?,
      averageExpenseAmount: Money.tryFromMap(
            map,
            paiseKey: 'averageExpenseAmountPaise',
            decimalKey: 'averageExpenseAmount',
          ) ??
          Money.zero,
      totalTransactionCount: map['totalTransactionCount'] as int,
    );
  }

  Map<String, dynamic> toMap() => {
        'highestSpendingDayOfWeek': highestSpendingDayOfWeek,
        'perDayAveragesPaise':
            perDayAverages.map((k, v) => MapEntry(k, v.minorUnits)),
        'mostFrequentCategoryId': mostFrequentCategoryId,
        'averageExpenseAmountPaise': averageExpenseAmount.minorUnits,
        'totalTransactionCount': totalTransactionCount,
      };
}

class Forecast {
  final Money projectedMonthTotal;
  final Money trailing3MonthAverageDailyRate;
  final bool onTrack;
  final Money subscriptionCost;

  const Forecast({
    required this.projectedMonthTotal,
    required this.trailing3MonthAverageDailyRate,
    required this.onTrack,
    this.subscriptionCost = Money.zero,
  });

  factory Forecast.fromMap(Map<String, dynamic> map) {
    return Forecast(
      projectedMonthTotal: Money.tryFromMap(
            map,
            paiseKey: 'projectedMonthTotalPaise',
            decimalKey: 'projectedMonthTotal',
          ) ??
          Money.zero,
      trailing3MonthAverageDailyRate: Money.tryFromMap(
            map,
            paiseKey: 'trailing3MonthAverageDailyRatePaise',
            decimalKey: 'trailing3MonthAverageDailyRate',
          ) ??
          Money.zero,
      onTrack: map['onTrack'] as bool,
      subscriptionCost: Money.tryFromMap(
            map,
            paiseKey: 'subscriptionCostPaise',
            decimalKey: 'subscriptionCost',
          ) ??
          Money.zero,
    );
  }

  Map<String, dynamic> toMap() => {
        'projectedMonthTotalPaise': projectedMonthTotal.minorUnits,
        'trailing3MonthAverageDailyRatePaise':
            trailing3MonthAverageDailyRate.minorUnits,
        'onTrack': onTrack,
        'subscriptionCostPaise': subscriptionCost.minorUnits,
      };
}

class MonthComparison {
  final Money currentTotal;
  final Money previousTotal;
  final double percentageChange;
  final List<CategoryComparison> categoryBreakdown;

  const MonthComparison({
    required this.currentTotal,
    required this.previousTotal,
    required this.percentageChange,
    required this.categoryBreakdown,
  });

  factory MonthComparison.fromMap(Map<String, dynamic> map) {
    return MonthComparison(
      currentTotal: Money.tryFromMap(
            map,
            paiseKey: 'currentTotalPaise',
            decimalKey: 'currentTotal',
          ) ??
          Money.zero,
      previousTotal: Money.tryFromMap(
            map,
            paiseKey: 'previousTotalPaise',
            decimalKey: 'previousTotal',
          ) ??
          Money.zero,
      percentageChange: (map['percentageChange'] as num).toDouble(),
      categoryBreakdown: (map['categoryBreakdown'] as List)
          .map((e) => CategoryComparison.fromMap(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'currentTotalPaise': currentTotal.minorUnits,
        'previousTotalPaise': previousTotal.minorUnits,
        'percentageChange': percentageChange,
        'categoryBreakdown': categoryBreakdown.map((e) => e.toMap()).toList(),
      };
}

class CategoryComparison {
  final String categoryId;
  final Money currentSpend;
  final Money previousSpend;

  const CategoryComparison({
    required this.categoryId,
    required this.currentSpend,
    required this.previousSpend,
  });

  factory CategoryComparison.fromMap(Map<String, dynamic> map) {
    return CategoryComparison(
      categoryId: map['categoryId'] as String,
      currentSpend: Money.tryFromMap(
            map,
            paiseKey: 'currentSpendPaise',
            decimalKey: 'currentSpend',
          ) ??
          Money.zero,
      previousSpend: Money.tryFromMap(
            map,
            paiseKey: 'previousSpendPaise',
            decimalKey: 'previousSpend',
          ) ??
          Money.zero,
    );
  }

  Map<String, dynamic> toMap() => {
        'categoryId': categoryId,
        'currentSpendPaise': currentSpend.minorUnits,
        'previousSpendPaise': previousSpend.minorUnits,
      };
}
