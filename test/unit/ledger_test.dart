import 'package:flutter_test/flutter_test.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/features/ledger/models/ledger_person.dart';

void main() {
  group('Ledger Models & Direction Logic', () {
    test('LedgerDirection correctly converts to and from DB strings', () {
      expect(LedgerDirection.fromString('gave'), LedgerDirection.owedToMe);
      expect(LedgerDirection.fromString('received'), LedgerDirection.iOwe);

      expect(LedgerDirection.owedToMe.toDbString(), 'gave');
      expect(LedgerDirection.iOwe.toDbString(), 'received');
    });

    test('LedgerEntry serializes toInsertMap and deserializes fromMap correctly', () {
      final now = DateTime(2026, 10, 14);
      final entry = LedgerEntry(
        id: 'entry-123',
        userId: 'user-abc',
        personId: 'person-xyz',
        amount: Money.parse('450.50'),
        direction: LedgerDirection.owedToMe,
        note: 'Dinner split',
        date: now,
        isSettled: false,
        createdAt: now,
      );

      final insertMap = entry.toInsertMap();
      expect(insertMap['user_id'], 'user-abc');
      expect(insertMap['person_id'], 'person-xyz');
      expect(insertMap['amount'], '450.50');
      expect(insertMap['direction'], 'gave');
      expect(insertMap['note'], 'Dinner split');
      expect(insertMap['entry_date'], '2026-10-14');
      expect(insertMap['is_settled'], false);

      final localMap = entry.toMap();
      expect(localMap['amount_paise'], 45050);
      expect(LedgerEntry.fromMap(localMap).amount, Money.parse('450.50'));

      final dbMap = {
        'id': 'entry-123',
        'user_id': 'user-abc',
        'person_id': 'person-xyz',
        'amount': 450.50,
        'direction': 'gave',
        'note': 'Dinner split',
        'entry_date': '2026-10-14T00:00:00.000',
        'is_settled': false,
        'created_at': '2026-10-14T10:00:00.000',
      };

      final fromMap = LedgerEntry.fromMap(dbMap);
      expect(fromMap.id, 'entry-123');
      expect(fromMap.amount, Money.parse('450.50'));
      expect(fromMap.direction, LedgerDirection.owedToMe);
      expect(fromMap.isSettled, false);
      expect(fromMap.note, 'Dinner split');
    });

    test('LedgerPerson serializes, deserializes, and computes avatar initials correctly', () {
      final now = DateTime(2026, 10, 14);
      final person = LedgerPerson(
        id: 'p-1',
        userId: 'u-1',
        name: 'Rahul Sharma',
        createdAt: now,
      );

      expect(person.avatarEmoji, 'RS');

      final insertMap = person.toInsertMap();
      expect(insertMap['name'], 'Rahul Sharma');
      expect(insertMap['user_id'], 'u-1');

      final fromMap = LedgerPerson.fromMap({
        'id': 'p-1',
        'user_id': 'u-1',
        'name': 'Priya',
        'created_at': '2026-10-14T12:00:00.000',
      });
      expect(fromMap.name, 'Priya');
      expect(fromMap.avatarEmoji, 'P');
    });

    test('calculates net balance correctly across gave and received entries', () {
      Money computeNetBalance(List<LedgerEntry> entries) {
        var net = Money.zero;
        for (final e in entries.where((e) => !e.isSettled)) {
          if (e.direction == LedgerDirection.owedToMe) {
            net += e.amount; // They owe me
          } else {
            net -= e.amount; // I owe them
          }
        }
        return net;
      }

      final entries = [
        LedgerEntry(
          id: '1',
          userId: 'u',
          personId: 'p',
          amount: Money.fromMajor(1000),
          direction: LedgerDirection.owedToMe, // +1000
          date: DateTime.now(),
          isSettled: false,
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: '2',
          userId: 'u',
          personId: 'p',
          amount: Money.fromMajor(300),
          direction: LedgerDirection.iOwe, // -300
          date: DateTime.now(),
          isSettled: false,
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: '3',
          userId: 'u',
          personId: 'p',
          amount: Money.fromMajor(500),
          direction: LedgerDirection.owedToMe,
          date: DateTime.now(),
          isSettled: true, // Settled -> ignored
          createdAt: DateTime.now(),
        ),
      ];

      final net = computeNetBalance(entries);
      expect(net, Money.fromMajor(700)); // 1000 - 300 = 700
    });

    test('calculates negative net balance accurately', () {
      final entries = [
        LedgerEntry(
          id: '1',
          userId: 'u',
          personId: 'p',
          amount: Money.parse('120.25'),
          direction: LedgerDirection.owedToMe,
          date: DateTime.now(),
          isSettled: false,
          createdAt: DateTime.now(),
        ),
        LedgerEntry(
          id: '2',
          userId: 'u',
          personId: 'p',
          amount: Money.parse('500.00'),
          direction: LedgerDirection.iOwe,
          date: DateTime.now(),
          isSettled: false,
          createdAt: DateTime.now(),
        ),
      ];

      var net = Money.zero;
      for (final e in entries) {
        net += e.direction == LedgerDirection.owedToMe ? e.amount : -e.amount;
      }
      expect(net.isNegative, isTrue);
      expect(net, Money.parse('-379.75'));
    });

    test('avatarInitials alias correctly returns avatar initials', () {
      final p1 = LedgerPerson(
        id: '1',
        userId: 'u',
        name: 'Amit Kumar',
        createdAt: DateTime.now(),
      );
      expect(p1.avatarInitials, 'AK');

      final p2 = LedgerPerson(
        id: '2',
        userId: 'u',
        name: 'Suresh',
        createdAt: DateTime.now(),
      );
      expect(p2.avatarInitials, 'S');
    });

    test('partial payment reduces active ledger net balance correctly', () {
      // User lent 1500 to Rahul
      final loan = LedgerEntry(
        id: '1',
        userId: 'u',
        personId: 'p',
        amount: Money.fromMajor(1500),
        direction: LedgerDirection.owedToMe,
        date: DateTime.now(),
        isSettled: false,
        createdAt: DateTime.now(),
      );

      // Rahul makes partial repayment of 600 via UPI
      final partialRepayment = LedgerEntry(
        id: '2',
        userId: 'u',
        personId: 'p',
        amount: Money.fromMajor(600),
        direction: LedgerDirection.iOwe,
        date: DateTime.now(),
        isSettled: false,
        note: 'Payment received via UPI',
        createdAt: DateTime.now(),
      );

      final entries = [loan, partialRepayment];
      var net = Money.zero;
      for (final e in entries.where((e) => !e.isSettled)) {
        net += e.direction == LedgerDirection.owedToMe ? e.amount : -e.amount;
      }

      expect(net, Money.fromMajor(900));
    });
  });
}
