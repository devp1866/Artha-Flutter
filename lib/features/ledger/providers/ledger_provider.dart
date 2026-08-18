import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/ledger_person.dart';
import '../models/ledger_entry.dart';
import '../models/ledger_reminder.dart';

// ─────────────────────────────────────────────
// Utility: Net balance for a person
// ─────────────────────────────────────────────
class PersonBalance {
  final LedgerPerson person;
  final double netBalance;       // positive = they owe me, negative = I owe them
  final DateTime? oldestActiveDate;   // oldest un-settled entry date (for "most overdue" sort)
  final DateTime? latestActivityDate; // most recent entry date, any status (for "recent activity" sort)

  const PersonBalance({
    required this.person,
    required this.netBalance,
    this.oldestActiveDate,
    this.latestActivityDate,
  });
}

class UnsettledEntryInfo {
  final LedgerEntry entry;
  final LedgerPerson person;
  final int daysOverdue;

  const UnsettledEntryInfo({
    required this.entry,
    required this.person,
    required this.daysOverdue,
  });
}

// ─────────────────────────────────────────────
// Repository
// ─────────────────────────────────────────────
class LedgerRepository {
  final SupabaseClient _client;
  const LedgerRepository(this._client);

  // People ──────────────────────────────────
  Future<List<LedgerPerson>> fetchPeople(String userId) async {
    final rows = await _client
        .from('ledger_people')
        .select()
        .eq('user_id', userId)
        .order('name', ascending: true);
    return (rows as List).map((r) => LedgerPerson.fromMap(r)).toList();
  }

  Future<LedgerPerson> insertPerson(LedgerPerson person) async {
    final row = await _client
        .from('ledger_people')
        .insert(person.toInsertMap())
        .select()
        .single();
    return LedgerPerson.fromMap(row);
  }

  Future<void> updatePerson(LedgerPerson person) async {
    await _client.from('ledger_people').update({
      'name': person.name,
    }).eq('id', person.id);
  }

  Future<void> deletePerson(String id) async {
    // entries and reminders cascade-deleted by DB FK
    await _client.from('ledger_people').delete().eq('id', id);
  }

  // Entries ─────────────────────────────────
  Future<List<LedgerEntry>> fetchEntriesForPerson(String personId) async {
    final rows = await _client
        .from('ledger_entries')
        .select()
        .eq('person_id', personId)
        .order('entry_date', ascending: false);
    return (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
  }

  Future<List<LedgerEntry>> fetchAllActiveEntries(String userId) async {
    final rows = await _client
        .from('ledger_entries')
        .select()
        .eq('user_id', userId)
        .eq('is_settled', false);
    return (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
  }

  /// Fetch ALL entries (settled + unsettled) for a user — used for "latest activity" sort.
  Future<List<LedgerEntry>> fetchAllEntries(String userId) async {
    final rows = await _client
        .from('ledger_entries')
        .select()
        .eq('user_id', userId)
        .order('entry_date', ascending: false);
    return (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
  }

  Future<LedgerEntry> insertEntry(LedgerEntry entry) async {
    final row = await _client.from('ledger_entries').insert(entry.toInsertMap()).select().single();
    return LedgerEntry.fromMap(row);
  }

  Future<void> updateEntry(LedgerEntry entry) async {
    await _client
        .from('ledger_entries')
        .update(entry.toInsertMap())
        .eq('id', entry.id);
  }

  Future<void> settleEntry(String id, {bool isSettled = true}) async {
    await _client
        .from('ledger_entries')
        .update({'is_settled': isSettled}).eq('id', id);
  }

  Future<void> settleAllForPerson(String personId) async {
    await _client
        .from('ledger_entries')
        .update({'is_settled': true})
        .eq('person_id', personId)
        .eq('is_settled', false);
  }

  Future<void> deleteEntry(String id) async {
    await _client.from('ledger_entries').delete().eq('id', id);
  }

  Future<void> resetLedger() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    // Delete all entries for user
    await _client.from('ledger_entries').delete().eq('user_id', userId);
    // Delete all people for user
    await _client.from('ledger_people').delete().eq('user_id', userId);
  }

  // Reminders ───────────────────────────────
  Future<List<LedgerReminder>> fetchReminders(String userId) async {
    final rows = await _client
        .from('ledger_reminders')
        .select()
        .eq('user_id', userId)
        .order('remind_at', ascending: true);
    return (rows as List).map((r) => LedgerReminder.fromMap(r)).toList();
  }

  Future<void> insertReminder(LedgerReminder reminder) async {
    await _client.from('ledger_reminders').insert(reminder.toInsertMap());
  }

  Future<void> markReminderDone(String id) async {
    await _client
        .from('ledger_reminders')
        .update({'is_done': true}).eq('id', id);
  }

  Future<void> deleteReminder(String id) async {
    await _client.from('ledger_reminders').delete().eq('id', id);
  }
}

// ─────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────
final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return LedgerRepository(ref.watch(supabaseClientProvider));
});

// People with computed net balances + sort metadata
final ledgerPeopleProvider =
    FutureProvider.autoDispose<List<PersonBalance>>((ref) async {
  final repo = ref.watch(ledgerRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final people = await repo.fetchPeople(userId);
  final activeEntries = await repo.fetchAllActiveEntries(userId);
  final allEntries = await repo.fetchAllEntries(userId);

  // personId → net balance (active only)
  final Map<String, double> balances = {};
  // personId → oldest active entry date
  final Map<String, DateTime> oldestActive = {};
  // personId → most recent entry date (any status)
  final Map<String, DateTime> latestActivity = {};

  for (final entry in activeEntries) {
    final sign = entry.direction == LedgerDirection.owedToMe ? 1.0 : -1.0;
    balances[entry.personId] =
        (balances[entry.personId] ?? 0.0) + (sign * entry.amount);
    final existing = oldestActive[entry.personId];
    if (existing == null || entry.date.isBefore(existing)) {
      oldestActive[entry.personId] = entry.date;
    }
  }

  for (final entry in allEntries) {
    final existing = latestActivity[entry.personId];
    if (existing == null || entry.date.isAfter(existing)) {
      latestActivity[entry.personId] = entry.date;
    }
  }

  return people
      .map((p) => PersonBalance(
            person: p,
            netBalance: balances[p.id] ?? 0.0,
            oldestActiveDate: oldestActive[p.id],
            latestActivityDate: latestActivity[p.id],
          ))
      .toList();
});

// Entries for a specific person
final ledgerEntriesProvider = FutureProvider.autoDispose
    .family<List<LedgerEntry>, String>((ref, personId) async {
  final repo = ref.watch(ledgerRepositoryProvider);
  return repo.fetchEntriesForPerson(personId);
});

// Unsettled entries joined with Person (for Reminders Screen)
final unsettledEntriesWithPersonProvider =
    FutureProvider.autoDispose<List<UnsettledEntryInfo>>((ref) async {
  final repo = ref.watch(ledgerRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  final people = await repo.fetchPeople(userId);
  final activeEntries = await repo.fetchAllActiveEntries(userId);
  
  final peopleMap = {for (var p in people) p.id: p};
  final today = DateTime.now();

  return activeEntries.map((e) {
    final person = peopleMap[e.personId]!;
    final diff = today.difference(e.date);
    return UnsettledEntryInfo(
      entry: e,
      person: person,
      daysOverdue: diff.inDays,
    );
  }).toList();
});

// All reminders (old system - keeping for legacy if needed)
final ledgerRemindersProvider =
    FutureProvider.autoDispose<List<LedgerReminder>>((ref) async {
  final repo = ref.watch(ledgerRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];
  return repo.fetchReminders(userId);
});

// ─────────────────────────────────────────────
// Helper for generating UUIDs
// ─────────────────────────────────────────────
const _uuid = Uuid();
String newLedgerId() => _uuid.v4();

