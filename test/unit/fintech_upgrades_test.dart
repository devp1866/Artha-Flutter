import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/categories/app_categories.dart';
import 'package:artha/core/providers/user_provider.dart';
import 'package:artha/core/services/report_service.dart';
import 'package:artha/core/utils/backup_crypto.dart';
import 'package:artha/core/utils/currency_formatter.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/core/utils/transaction_text_parser.dart';
import 'package:artha/features/analytics/models/budget.dart';
import 'package:artha/features/analytics/providers/budget_provider.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/expenses/widgets/merchant_autocomplete_bar.dart';
import 'package:artha/features/history/providers/history_paginated_provider.dart';
import 'package:artha/features/home/providers/home_layout_provider.dart';
import 'package:artha/features/insights/models/monthly_recap.dart';
import 'package:artha/features/insights/screens/widgets/weekly_heatmap.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/features/ledger/providers/split_reimbursement_provider.dart';
import 'package:artha/features/tags/models/tag.dart';

void main() {
  group('Merchant Autocomplete Suggestion Tests', () {
    test('creates MerchantSuggestion with expected fields', () {
      const suggestion = MerchantSuggestion(
        name: 'Starbucks',
        categoryId: 'cat_food',
        tags: [],
        count: 5,
      );

      expect(suggestion.name, equals('Starbucks'));
      expect(suggestion.categoryId, equals('cat_food'));
      expect(suggestion.count, equals(5));
      expect(suggestion.tags, isEmpty);
    });
  });

  group('Monogram Initials Logic Tests', () {
    String computeInitials(String name) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) return '🧑';
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length > 1) {
        final first = parts[0].isNotEmpty ? parts[0][0] : '';
        final second = parts[1].isNotEmpty ? parts[1][0] : '';
        final combined = '$first$second'.toUpperCase();
        if (combined.isNotEmpty) return combined;
      }
      return trimmed.substring(0, trimmed.length > 2 ? 2 : trimmed.length).toUpperCase();
    }

    test('generates two-letter initials for first and last name', () {
      expect(computeInitials('John Doe'), equals('JD'));
      expect(computeInitials('sundar pichai'), equals('SP'));
    });

    test('handles single name with first two letters', () {
      expect(computeInitials('Artha'), equals('AR'));
      expect(computeInitials('A'), equals('A'));
    });

    test('handles empty or blank name gracefully', () {
      expect(computeInitials(''), equals('🧑'));
      expect(computeInitials('   '), equals('🧑'));
    });

    test('handles names with extra whitespace between words', () {
      expect(computeInitials('  Elon    Musk  '), equals('EM'));
    });
  });

  group('WhatsApp Reminder Template Text Generation Tests', () {
    String generateMessage({
      required String personName,
      required Money netBalance,
      required String currencyCode,
      required String tone,
      required List<LedgerEntry> entries,
    }) {
      final absAmount = formatCurrency(netBalance.abs(), currencyCode);
      final isDebtor = netBalance.isPositive;
      final recentNote = entries.isNotEmpty && entries.first.note != null && entries.first.note!.isNotEmpty
          ? entries.first.note!
          : 'recent expenses';

      if (tone == 'casual') {
        return isDebtor
            ? 'Hey $personName! Just balancing my monthly expenses on Artha. Whenever you get a moment, here\'s the pending $absAmount from our $recentNote. Thanks! 🙏'
            : 'Hey $personName! Just checking my Artha ledger. I have a pending balance of $absAmount to send you for $recentNote. Let me know your UPI / preferred payment mode! 👍';
      } else if (tone == 'direct') {
        return isDebtor
            ? 'Hi $personName, friendly reminder regarding the pending balance of $absAmount on Artha. Let me know once settled. Cheers!'
            : 'Hi $personName, reminder to settle our pending balance of $absAmount on Artha. Let me know how you\'d like to receive it.';
      } else {
        final buffer = StringBuffer();
        buffer.writeln('📋 *Ledger Statement for $personName*');
        buffer.writeln('💰 *Net Pending: $absAmount*\n');
        buffer.writeln('*Unsettled Transactions:*');
        for (final e in entries.take(5)) {
          final note = e.note?.isNotEmpty == true ? e.note! : 'Transaction';
          buffer.writeln('• $note - ${formatCurrency(e.amount, currencyCode)}');
        }
        buffer.writeln('\n_Shared via Artha Expense & Personal Ledger_');
        return buffer.toString();
      }
    }

    final testEntries = [
      LedgerEntry(
        id: 'entry_1',
        userId: 'user_1',
        personId: 'person_1',
        amount: Money.fromMajor(450),
        direction: LedgerDirection.owedToMe,
        note: 'Dinner split',
        date: DateTime(2026, 10, 14),
        createdAt: DateTime(2026, 10, 14),
      ),
    ];

    test('generates casual reminder when contact owes user', () {
      final msg = generateMessage(
        personName: 'Rahul',
        netBalance: Money.fromMajor(450),
        currencyCode: 'INR',
        tone: 'casual',
        entries: testEntries,
      );

      expect(msg, contains('Hey Rahul!'));
      expect(msg, contains('₹450.00'));
      expect(msg, contains('Dinner split'));
    });

    test('generates direct reminder when contact owes user', () {
      final msg = generateMessage(
        personName: 'Rahul',
        netBalance: Money.fromMajor(450),
        currencyCode: 'INR',
        tone: 'direct',
        entries: testEntries,
      );

      expect(msg, contains('Hi Rahul, friendly reminder regarding the pending balance of ₹450.00 on Artha.'));
    });

    test('generates structured ledger statement with breakdown', () {
      final msg = generateMessage(
        personName: 'Rahul',
        netBalance: Money.fromMajor(450),
        currencyCode: 'INR',
        tone: 'statement',
        entries: testEntries,
      );

      expect(msg, contains('*Ledger Statement for Rahul*'));
      expect(msg, contains('*Net Pending: ₹450.00*'));
      expect(msg, contains('• Dinner split - ₹450.00'));
      expect(msg, contains('_Shared via Artha Expense & Personal Ledger_'));
    });
  });

  group('PDF Currency Formatting Tests', () {
    test('uses localized symbol when Unicode font is loaded', () {
      expect(
        ReportService.formatPdfAmount(Money.fromMajor(150000), 'INR', hasUnicodeFont: true),
        equals('₹1,50,000.00'),
      );
      expect(
        ReportService.formatPdfAmount(Money.parse('49.50'), 'EUR', hasUnicodeFont: true),
        equals('€49.50'),
      );
    });

    test('falls back safely to ASCII currency code when offline', () {
      expect(
        ReportService.formatPdfAmount(Money.fromMajor(150000), 'INR', hasUnicodeFont: false),
        equals('INR 1,50,000.00'),
      );
      expect(
        ReportService.formatPdfAmount(Money.parse('1234.50'), 'USD', hasUnicodeFont: false),
        equals('USD 1,234.50'),
      );
    });
  });

  group('User Identity Resolution Tests', () {
    test('prioritizes explicit onboarding/display name over email fallback', () {
      expect(
        resolveGreetingName(userName: 'dev kumar', email: 'test99@example.com'),
        equals('Dev'),
      );
      expect(
        resolveAvatarInitial(userName: 'Priya', email: 'alex@example.com'),
        equals('P'),
      );
    });

    test('falls back cleanly to email local part when display name is unset', () {
      expect(
        resolveGreetingName(userName: null, email: 'arjun.1998@gmail.com'),
        equals('Arjun'),
      );
      expect(
        resolveAvatarInitial(userName: '  ', email: 'meera@example.com'),
        equals('M'),
      );
      expect(resolveAvatarInitial(userName: null, email: null), equals('A'));
    });
  });

  group('History Smart Search & Filter Equality Tests', () {
    final categories = [
      const AppCategory(
        id: 'food',
        name: 'Food & Dining',
        icon: Icons.fastfood_rounded,
        color: Colors.orange,
        bgColor: Colors.black,
      ),
      const AppCategory(
        id: 'travel',
        name: 'Transport',
        icon: Icons.directions_car_rounded,
        color: Colors.blue,
        bgColor: Colors.black,
      ),
    ];

    final splitTag = Tag(id: 'tag_split', userId: 'u1', name: 'split');
    final expenses = [
      Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'food',
        amount: Money.fromMajor(450),
        date: DateTime(2026, 10, 5),
        note: 'Swiggy lunch',
        createdAt: DateTime(2026, 10, 5),
        tags: [splitTag],
      ),
      Expense(
        id: 'e2',
        userId: 'u1',
        categoryId: 'travel',
        amount: Money.fromMajor(1200),
        date: DateTime(2026, 10, 6),
        note: 'Cab ride',
        createdAt: DateTime(2026, 10, 6),
      ),
    ];

    test('distinguishes HistoryFilters with same length but different IDs', () {
      const a = HistoryFilters(categoryIds: ['food']);
      const b = HistoryFilters(categoryIds: ['travel']);
      expect(a == b, isFalse);
    });

    test('matches category name, #tag, exact amount, and >threshold queries', () {
      expect(
        filterAndSortExpenses(
          expenses: expenses,
          filters: const HistoryFilters(searchText: 'transport'),
          categories: categories,
        ).map((e) => e.id),
        equals(['e2']),
      );

      expect(
        filterAndSortExpenses(
          expenses: expenses,
          filters: const HistoryFilters(searchText: '#split'),
          categories: categories,
        ).map((e) => e.id),
        equals(['e1']),
      );

      expect(
        filterAndSortExpenses(
          expenses: expenses,
          filters: const HistoryFilters(searchText: '>500'),
          categories: categories,
        ).map((e) => e.id),
        equals(['e2']),
      );

      expect(
        filterAndSortExpenses(
          expenses: expenses,
          filters: const HistoryFilters(searchText: '450'),
          categories: categories,
        ).map((e) => e.id),
        equals(['e1']),
      );
    });
  });

  group('Monthly Recap Digest Computation Tests', () {
    test('computes totals, category movers, budget delta, and zero-spend days', () {
      final expenses = [
        // September (previous)
        Expense(
          id: 'p1',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(1000),
          date: DateTime(2026, 9, 10),
          createdAt: DateTime(2026, 9, 10),
        ),
        // October (target) across 5 distinct days
        for (int d = 1; d <= 5; d++)
          Expense(
            id: 'o$d',
            userId: 'u1',
            categoryId: 'food',
            amount: Money.fromMajor(500),
            date: DateTime(2026, 10, d),
            createdAt: DateTime(2026, 10, d),
          ),
      ];

      final budgets = [
        const Budget(
          id: 'b1',
          userId: 'u1',
          year: 2026,
          month: 10,
          categoryId: null,
          amount: Money.fromMinorUnits(400000),
        ),
      ];

      final recap = computeMonthlyRecap(
        targetMonth: DateTime(2026, 10, 1),
        allExpenses: expenses,
        targetBudgets: budgets,
      );

      expect(recap, isNotNull);
      expect(recap!.totalSpent, equals(Money.fromMajor(2500)));
      expect(recap.transactionCount, equals(5));
      expect(recap.budgetDelta, equals(Money.fromMajor(1500)));
      expect(recap.momPercentChange, equals(150));
      expect(recap.biggestIncrease?.categoryId, equals('food'));
      expect(recap.biggestIncrease?.delta, equals(Money.fromMajor(1500)));
      expect(recap.noSpendDays, equals(26)); // 31 - 5 active days
    });

    test('omits noSpendDays when fewer than 5 days were logged', () {
      final expenses = [
        Expense(
          id: 'o1',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(500),
          date: DateTime(2026, 10, 1),
          createdAt: DateTime(2026, 10, 1),
        ),
      ];

      final recap = computeMonthlyRecap(
        targetMonth: DateTime(2026, 10, 1),
        allExpenses: expenses,
      );

      expect(recap, isNotNull);
      expect(recap!.noSpendDays, isNull);
    });
  });

  group('Phase 2: Transaction Text & Clipboard Parser Tests', () {
    test('parses bank/UPI alert with amount and merchant', () {
      final parsed = parseTransactionText(
        'Rs. 450.50 debited from a/c XX1234 via UPI to SWIGGY',
        requireAlertSignals: true,
      );
      expect(parsed, isNotNull);
      expect(parsed!.amount, equals(Money.parse('450.50')));
      expect(parsed.isBankAlert, isTrue);
    });

    test('parses NL snippet when alert signals not required, rejects when required', () {
      final nl = parseTransactionText('320 coffee');
      expect(nl, isNotNull);
      expect(nl!.amount, equals(Money.fromMajor(320)));
      expect(nl.isBankAlert, isFalse);

      final strict = parseTransactionText('320 coffee', requireAlertSignals: true);
      expect(strict, isNull);
    });

    test('rejects URLs and OTP verification messages', () {
      expect(parseTransactionText('https://example.com/pay/450'), isNull);
      expect(
        parseTransactionText('Your OTP is 482910. Valid for 5 mins.', requireAlertSignals: false),
        isNull,
      );
    });
  });

  group('Phase 2: Weekly Heatmap True Calendar Occurrence Average', () {
    test('returns zeros for empty list and divides by actual weekday occurrences', () {
      final emptyAvg = computeAverageSpendByWeekday(const []);
      expect(emptyAvg.values.every((v) => v.isZero), isTrue);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final weekAgo = today.subtract(const Duration(days: 7));
      final expenses = [
        Expense(
          id: 'w1',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(100),
          date: weekAgo,
          createdAt: weekAgo,
        ),
        Expense(
          id: 'w2',
          userId: 'u1',
          categoryId: 'food',
          amount: Money.fromMajor(300),
          date: today,
          createdAt: today,
        ),
      ];

      final avg = computeAverageSpendByWeekday(expenses);
      // Window is [today-7d .. today] -> today's weekday occurs twice (t-7 and t).
      expect(avg[today.weekday], equals(Money.fromMajor(200)));
    });
  });

  group('Phase 2: Budget Burn-Rate Pace Projection', () {
    test('computes on-track, warning-pace, over-budget, and past-month null', () {
      final activeMonth = DateTime(2026, 11, 1);
      final midMonth = DateTime(2026, 11, 15);

      final onTrack = computeBudgetPaceProjection(
        spent: Money.fromMajor(1500),
        budget: Money.fromMajor(6000),
        month: activeMonth,
        now: midMonth,
      );
      expect(onTrack, isNotNull);
      expect(onTrack!.isOverBudget, isFalse);
      expect(onTrack.willExceed, isFalse);
      expect(onTrack.dailyRate, equals(Money.fromMajor(100)));
      expect(onTrack.projectedEndSpend, equals(Money.fromMajor(3000)));

      final fastPace = computeBudgetPaceProjection(
        spent: Money.fromMajor(4500),
        budget: Money.fromMajor(6000),
        month: activeMonth,
        now: midMonth,
      );
      expect(fastPace, isNotNull);
      expect(fastPace!.isOverBudget, isFalse);
      expect(fastPace.willExceed, isTrue);
      expect(fastPace.estimatedDaysUntilExhausted, equals(5.0));

      final exceeded = computeBudgetPaceProjection(
        spent: Money.fromMajor(6500),
        budget: Money.fromMajor(6000),
        month: activeMonth,
        now: midMonth,
      );
      expect(exceeded, isNotNull);
      expect(exceeded!.isOverBudget, isTrue);
      expect(exceeded.estimatedDaysUntilExhausted, equals(0.0));

      final pastMonth = computeBudgetPaceProjection(
        spent: Money.fromMajor(1000),
        budget: Money.fromMajor(5000),
        month: DateTime(2026, 10, 1),
        now: midMonth,
      );
      expect(pastMonth, isNull);
    });
  });

  group('Phase 3: Encrypted Backup Crypto Tests (AES-256-GCM v2 + legacy v1)', () {
    test('encrypts and decrypts v2 AES-256-GCM backup JSON off UI thread', () async {
      const payload = '{"app":"Artha","version":2,"records":[1,2,3]}';
      final envelope = await encryptBackupJsonAsync(payload, 'S3curePassphrase!');

      expect(isEncryptedBackupEnvelope(envelope), isTrue);
      expect(isEncryptedBackupEnvelope(payload), isFalse);
      expect(envelope, contains('"v":2'));
      expect(envelope, contains('"cipher":"aes-256-gcm"'));
      expect(envelope, contains('"iterations":600000'));

      final decrypted =
          await decryptBackupEnvelopeAsync(envelope, 'S3curePassphrase!');
      expect(decrypted, equals(payload));
    });

    test('fails on wrong passphrase or tampered v2 payload', () async {
      const payload = '{"app":"Artha","secret":42}';
      final envelope = await encryptBackupJsonAsync(payload, 'correct-pass');

      await expectLater(
        () => decryptBackupEnvelopeAsync(envelope, 'wrong-pass'),
        throwsFormatException,
      );

      final tampered = envelope.replaceAll(
        RegExp(r'"ciphertext":"[^"]+"'),
        '"ciphertext":"AAAA"',
      );
      await expectLater(
        () => decryptBackupEnvelopeAsync(tampered, 'correct-pass'),
        throwsFormatException,
      );
    });

    test('continues to decrypt legacy v1 backup envelopes read-only', () async {
      const payload = '{"app":"Artha","version":1,"legacy":true}';
      final legacyEnvelope = encryptLegacyV1ForTest(payload, 'legacy-pass');
      expect(legacyEnvelope, contains('"v":1'));

      final decrypted =
          await decryptBackupEnvelopeAsync(legacyEnvelope, 'legacy-pass');
      expect(decrypted, equals(payload));
    });
  });

  group('Phase 2: Modular Home Layout Config Tests', () {
    test('supports toggle, reorder, JSON roundtrip, and new section fallback', () {
      final defaults = HomeLayoutConfig.defaults();
      expect(defaults.sections.length, equals(HomeSectionId.values.length));
      expect(defaults.isEnabled(HomeSectionId.heroSummary), isTrue);

      final toggled = defaults.toggle(HomeSectionId.alerts, false);
      expect(toggled.isEnabled(HomeSectionId.alerts), isFalse);

      final reordered = toggled.reorder(0, 3);
      expect(reordered.sections[2].id, equals(HomeSectionId.heroSummary));

      final decoded = HomeLayoutConfig.decodeJson(reordered.encodeJson());
      expect(decoded.sections.length, equals(HomeSectionId.values.length));
      expect(decoded.isEnabled(HomeSectionId.alerts), isFalse);
      expect(decoded.sections[2].id, equals(HomeSectionId.heroSummary));
    });
  });

  group('Phase 2: Split Reimbursement Offset Calculation', () {
    test('sums recoveries matching target calendar month only', () {
      final items = [
        SplitReimbursement(
          entryId: 'e1',
          personName: 'Aarav',
          amount: Money.fromMajor(450),
          recoveredAt: DateTime(2026, 11, 5),
        ),
        SplitReimbursement(
          entryId: 'e2',
          personName: 'Meera',
          amount: Money.fromMajor(250),
          recoveredAt: DateTime(2026, 11, 20),
        ),
        SplitReimbursement(
          entryId: 'e3',
          personName: 'Old',
          amount: Money.fromMajor(900),
          recoveredAt: DateTime(2026, 10, 28),
        ),
      ];

      expect(
        computeMonthReimbursementTotal(items, DateTime(2026, 11, 1)),
        equals(Money.fromMajor(700)),
      );
      expect(
        computeMonthReimbursementTotal(items, DateTime(2026, 10, 1)),
        equals(Money.fromMajor(900)),
      );
      expect(
        computeMonthReimbursementTotal(items, DateTime(2026, 9, 1)),
        equals(Money.zero),
      );
    });
  });
}
