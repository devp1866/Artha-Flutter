import 'package:flutter_test/flutter_test.dart';
import 'package:artha/features/expenses/widgets/merchant_autocomplete_bar.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/core/utils/currency_formatter.dart';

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
      required double netBalance,
      required String currencyCode,
      required String tone,
      required List<LedgerEntry> entries,
    }) {
      final absAmount = formatCurrency(netBalance.abs(), currencyCode);
      final isDebtor = netBalance > 0;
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
        amount: 450.0,
        direction: LedgerDirection.owedToMe,
        note: 'Dinner split',
        date: DateTime(2026, 10, 14),
        createdAt: DateTime(2026, 10, 14),
      ),
    ];

    test('generates casual reminder when contact owes user', () {
      final msg = generateMessage(
        personName: 'Rahul',
        netBalance: 450.0,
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
        netBalance: 450.0,
        currencyCode: 'INR',
        tone: 'direct',
        entries: testEntries,
      );

      expect(msg, contains('Hi Rahul, friendly reminder regarding the pending balance of ₹450.00 on Artha.'));
    });

    test('generates structured ledger statement with breakdown', () {
      final msg = generateMessage(
        personName: 'Rahul',
        netBalance: 450.0,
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
}
