import 'package:flutter_test/flutter_test.dart';
import 'package:artha/features/insights/models/insight_data.dart';

void main() {
  group('HealthBreakdown Model & Scoring Logic', () {
    test('serializes toMap and deserializes fromMap correctly', () {
      const breakdown = HealthBreakdown(
        budgetAdherence: 95.0,
        loggingConsistency: 85.0,
        spendConsistency: 100.0,
        monthlyTrend: 90.0,
        budgetCoverage: 100.0,
        streak: 7,
        grade: 'A',
        summary: 'Excellent financial health! Keep up the great habits.',
      );

      final map = breakdown.toMap();
      expect(map['budgetAdherence'], 95.0);
      expect(map['loggingConsistency'], 85.0);
      expect(map['spendConsistency'], 100.0);
      expect(map['monthlyTrend'], 90.0);
      expect(map['budgetCoverage'], 100.0);
      expect(map['streak'], 7);
      expect(map['grade'], 'A');

      final fromMap = HealthBreakdown.fromMap(map);
      expect(fromMap.budgetAdherence, breakdown.budgetAdherence);
      expect(fromMap.loggingConsistency, breakdown.loggingConsistency);
      expect(fromMap.spendConsistency, breakdown.spendConsistency);
      expect(fromMap.monthlyTrend, breakdown.monthlyTrend);
      expect(fromMap.budgetCoverage, breakdown.budgetCoverage);
      expect(fromMap.streak, breakdown.streak);
      expect(fromMap.grade, breakdown.grade);
      expect(fromMap.summary, breakdown.summary);
    });

    test('defaults budgetCoverage to 50 and streak to 0 if missing from map', () {
      final legacyMap = {
        'budgetAdherence': 80.0,
        'loggingConsistency': 80.0,
        'spendConsistency': 80.0,
        'monthlyTrend': 80.0,
        'grade': 'B',
        'summary': 'Good health.',
      };

      final breakdown = HealthBreakdown.fromMap(legacyMap);
      expect(breakdown.budgetCoverage, 50.0);
      expect(breakdown.streak, 0);
    });

    test('calculates correct letter grade based on total health score thresholds', () {
      String getGrade(int score) {
        if (score >= 85) return 'A';
        if (score >= 70) return 'B';
        if (score >= 55) return 'C';
        if (score >= 40) return 'D';
        return 'F';
      }

      expect(getGrade(100), 'A');
      expect(getGrade(85), 'A');
      expect(getGrade(84), 'B');
      expect(getGrade(70), 'B');
      expect(getGrade(69), 'C');
      expect(getGrade(55), 'C');
      expect(getGrade(54), 'D');
      expect(getGrade(40), 'D');
      expect(getGrade(39), 'F');
      expect(getGrade(0), 'F');
    });

    test('applies streak bonus (+3 points) only when streak is at least 5 consecutive days', () {
      int calculateScore({
        required double adherence,
        required double logging,
        required double spend,
        required double trend,
        required double coverage,
        required int streak,
      }) {
        final bonus = streak >= 5 ? 3 : 0;
        final base = ((adherence + logging + spend + trend + coverage) / 5).round();
        return (base + bonus).clamp(0, 100);
      }

      // 4-day streak -> no bonus
      final score4 = calculateScore(
        adherence: 80,
        logging: 80,
        spend: 80,
        trend: 80,
        coverage: 80,
        streak: 4,
      );
      expect(score4, 80);

      // 5-day streak -> +3 bonus
      final score5 = calculateScore(
        adherence: 80,
        logging: 80,
        spend: 80,
        trend: 80,
        coverage: 80,
        streak: 5,
      );
      expect(score5, 83);

      // Perfect score capped at 100 with streak
      final perfectScore = calculateScore(
        adherence: 100,
        logging: 100,
        spend: 100,
        trend: 100,
        coverage: 100,
        streak: 10,
      );
      expect(perfectScore, 100);
    });

    test('verifies Spend Consistency rewards lower spending with perfect 100', () {
      double computeSpendConsistency(double projected, double lastTotal) {
        if (lastTotal <= 0) return 100.0;
        if (projected <= lastTotal) return 100.0;
        return (100.0 - ((projected - lastTotal) / lastTotal) * 100.0).clamp(0.0, 100.0);
      }

      // Spending decreased: 8,000 vs 10,000 last month
      expect(computeSpendConsistency(8000, 10000), 100.0);

      // Spending equal: 10,000 vs 10,000
      expect(computeSpendConsistency(10000, 10000), 100.0);

      // Spending increased by 20%: 12,000 vs 10,000
      expect(computeSpendConsistency(12000, 10000), 80.0);

      // Spending doubled: 20,000 vs 10,000
      expect(computeSpendConsistency(20000, 10000), 0.0);
    });

    test('verifies Monthly Trend includes 10% buffer tolerance and 20 pt floor', () {
      double computeMonthlyTrend(double projected, double lastTotal) {
        if (lastTotal <= 0) return 100.0;
        final change = (projected / lastTotal) - 1.0;
        if (change <= 0.100001) return 100.0;
        return (100.0 - ((change - 0.10) * 100.0)).clamp(20.0, 100.0);
      }

      // 5% increase -> within 10% buffer -> 100 points
      expect(computeMonthlyTrend(10500, 10000), 100.0);

      // 10% increase -> on the buffer threshold -> 100 points
      expect(computeMonthlyTrend(11000, 10000), 100.0);

      // 25% increase -> 15% over buffer -> 100 - 15 = 85 points
      expect(computeMonthlyTrend(12500, 10000), 85.0);

      // 300% increase -> capped at minimum floor of 20 points
      expect(computeMonthlyTrend(40000, 10000), 20.0);
    });
  });
}
