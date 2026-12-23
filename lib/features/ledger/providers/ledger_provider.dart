import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';
import '../models/ledger_person.dart';
import '../models/ledger_entry.dart';
import '../models/ledger_reminder.dart';

// ─────────────────────────────────────────────
// Utility: Net balance for a person
// ─────────────────────────────────────────────
class PersonBalance {
  final LedgerPerson person;
  final Money netBalance;       // positive = they owe me, negative = I owe them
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
  final OfflineCacheService? _cache;
  const LedgerRepository(this._client, [this._cache]);

  // People ──────────────────────────────────
  Future<List<LedgerPerson>> fetchPeople(String userId) async {
    final cached = _cache?.getCachedLedgerPeople(userId);
    try {
      final rows = await _client
          .from('ledger_people')
          .select()
          .eq('user_id', userId)
          .order('name', ascending: true)
          .timeout(const Duration(seconds: 8));
      final remote = (rows as List).map((r) => LedgerPerson.fromMap(r)).toList();
      final merged = _mergePendingPeople(userId, remote);
      await _cache?.cacheLedgerPeople(userId, merged);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingPeople(userId, cached);
      }
      return _mergePendingPeople(userId, <LedgerPerson>[]);
    }
  }

  List<LedgerPerson> _mergePendingPeople(
    String userId,
    List<LedgerPerson> base,
  ) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<LedgerPerson>.from(base);
    for (final m in mutations) {
      if (m.action == OfflineAction.insertLedgerPerson) {
        final person = LedgerPerson.fromMap(m.payload);
        final idx = list.indexWhere((p) => p.id == person.id);
        if (idx >= 0) {
          list[idx] = person;
        } else {
          list.add(person);
        }
      } else if (m.action == OfflineAction.updateLedgerPerson) {
        final person = LedgerPerson.fromMap(m.payload);
        final idx = list.indexWhere((p) => p.id == person.id);
        if (idx >= 0) {
          list[idx] = person;
        }
      } else if (m.action == OfflineAction.deleteLedgerPerson) {
        final id = m.payload['id'] as String;
        list.removeWhere((p) => p.id == id);
      }
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<LedgerPerson> insertPerson(LedgerPerson person) async {
    final effectivePerson = person.id.isEmpty
        ? person.copyWith(id: newLedgerId())
        : person;

    await _cache?.saveLocalLedgerPerson(effectivePerson);

    try {
      final row = await _client
          .from('ledger_people')
          .insert(effectivePerson.toInsertMap())
          .select()
          .single()
          .timeout(const Duration(seconds: 6));
      final remotePerson = LedgerPerson.fromMap(row);
      await _cache?.saveLocalLedgerPerson(remotePerson);
      return remotePerson;
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: effectivePerson.userId,
        action: OfflineAction.insertLedgerPerson,
        payload: effectivePerson.toMap(),
        createdAt: DateTime.now(),
      ));
      return effectivePerson;
    }
  }

  Future<void> updatePerson(LedgerPerson person) async {
    await _cache?.saveLocalLedgerPerson(person);
    try {
      await _client.from('ledger_people').update({
        'name': person.name,
      }).eq('id', person.id).timeout(const Duration(seconds: 6));
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: person.userId,
        action: OfflineAction.updateLedgerPerson,
        payload: person.toMap(),
        createdAt: DateTime.now(),
      ));
    }
  }

  Future<void> deletePerson(String id, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid != null) {
      await _cache?.removeLocalLedgerPerson(id, uid);
    }
    try {
      await _client.from('ledger_people').delete().eq('id', id).timeout(const Duration(seconds: 6));
    } catch (_) {
      if (uid != null) {
        await _cache?.enqueueMutation(OfflineMutation(
          id: const Uuid().v4(),
          userId: uid,
          action: OfflineAction.deleteLedgerPerson,
          payload: {'id': id},
          createdAt: DateTime.now(),
        ));
      }
    }
  }

  // Entries ─────────────────────────────────
  Future<List<LedgerEntry>> fetchEntriesForPerson(String personId) async {
    final uid = _client.auth.currentUser?.id;
    final cached = uid != null
        ? _cache?.getCachedLedgerEntries(uid)?.where((e) => e.personId == personId).toList()
        : null;

    try {
      final rows = await _client
          .from('ledger_entries')
          .select()
          .eq('person_id', personId)
          .order('entry_date', ascending: false)
          .timeout(const Duration(seconds: 8));
      final remote = (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
      if (uid != null) {
        return _mergePendingEntries(uid, remote, personId: personId);
      }
      return remote;
    } catch (_) {
      if (cached != null && uid != null) {
        return _mergePendingEntries(uid, cached, personId: personId);
      }
      if (uid != null) {
        return _mergePendingEntries(uid, <LedgerEntry>[], personId: personId);
      }
      return [];
    }
  }

  Future<List<LedgerEntry>> fetchAllActiveEntries(String userId) async {
    final cached = _cache?.getCachedLedgerEntries(userId)?.where((e) => !e.isSettled).toList();
    try {
      final rows = await _client
          .from('ledger_entries')
          .select()
          .eq('user_id', userId)
          .eq('is_settled', false)
          .timeout(const Duration(seconds: 8));
      final remote = (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
      final merged = _mergePendingEntries(userId, remote, activeOnly: true);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingEntries(userId, cached, activeOnly: true);
      }
      return _mergePendingEntries(userId, <LedgerEntry>[], activeOnly: true);
    }
  }

  /// Fetch ALL entries (settled + unsettled) for a user — used for "latest activity" sort.
  Future<List<LedgerEntry>> fetchAllEntries(String userId) async {
    final cached = _cache?.getCachedLedgerEntries(userId);
    try {
      final rows = await _client
          .from('ledger_entries')
          .select()
          .eq('user_id', userId)
          .order('entry_date', ascending: false)
          .timeout(const Duration(seconds: 8));
      final remote = (rows as List).map((r) => LedgerEntry.fromMap(r)).toList();
      final merged = _mergePendingEntries(userId, remote);
      await _cache?.cacheLedgerEntries(userId, merged);
      return merged;
    } catch (_) {
      if (cached != null) {
        return _mergePendingEntries(userId, cached);
      }
      return _mergePendingEntries(userId, <LedgerEntry>[]);
    }
  }

  List<LedgerEntry> _mergePendingEntries(
    String userId,
    List<LedgerEntry> base, {
    String? personId,
    bool? activeOnly,
  }) {
    final cache = _cache;
    if (cache == null) return base;
    final mutations = cache.getPendingMutations(userId);
    if (mutations.isEmpty) return base;

    final list = List<LedgerEntry>.from(base);

    for (final m in mutations) {
      if (m.action == OfflineAction.insertLedgerEntry) {
        final entry = LedgerEntry.fromMap(m.payload);
        if (personId != null && entry.personId != personId) continue;
        if (activeOnly == true && entry.isSettled) continue;

        final idx = list.indexWhere((e) => e.id == entry.id);
        if (idx >= 0) {
          list[idx] = entry;
        } else {
          list.insert(0, entry);
        }
      } else if (m.action == OfflineAction.updateLedgerEntry) {
        final entry = LedgerEntry.fromMap(m.payload);
        if (personId != null && entry.personId != personId) continue;
        final idx = list.indexWhere((e) => e.id == entry.id);
        if (idx >= 0) {
          if (activeOnly == true && entry.isSettled) {
            list.removeAt(idx);
          } else {
            list[idx] = entry;
          }
        }
      } else if (m.action == OfflineAction.settleLedgerEntry) {
        final id = m.payload['id'] as String;
        final isSettled = m.payload['isSettled'] as bool? ?? true;
        final idx = list.indexWhere((e) => e.id == id);
        if (idx >= 0) {
          if (activeOnly == true && isSettled) {
            list.removeAt(idx);
          } else {
            list[idx] = list[idx].copyWith(isSettled: isSettled);
          }
        }
      } else if (m.action == OfflineAction.settleAllLedgerEntriesForPerson) {
        final pId = m.payload['personId'] as String;
        if (activeOnly == true) {
          list.removeWhere((e) => e.personId == pId);
        } else {
          for (var i = 0; i < list.length; i++) {
            if (list[i].personId == pId) {
              list[i] = list[i].copyWith(isSettled: true);
            }
          }
        }
      } else if (m.action == OfflineAction.deleteLedgerEntry) {
        final id = m.payload['id'] as String;
        list.removeWhere((e) => e.id == id);
      }
    }

    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<LedgerEntry> insertEntry(LedgerEntry entry) async {
    final effectiveEntry = entry.id.isEmpty
        ? entry.copyWith(id: newLedgerId())
        : entry;

    await _cache?.saveLocalLedgerEntry(effectiveEntry);

    try {
      final row = await _client
          .from('ledger_entries')
          .insert(effectiveEntry.toInsertMap())
          .select()
          .single()
          .timeout(const Duration(seconds: 6));
      final remoteEntry = LedgerEntry.fromMap(row);
      await _cache?.saveLocalLedgerEntry(remoteEntry);
      return remoteEntry;
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: effectiveEntry.userId,
        action: OfflineAction.insertLedgerEntry,
        payload: effectiveEntry.toMap(),
        createdAt: DateTime.now(),
      ));
      return effectiveEntry;
    }
  }

  Future<void> updateEntry(LedgerEntry entry) async {
    await _cache?.saveLocalLedgerEntry(entry);
    try {
      await _client
          .from('ledger_entries')
          .update(entry.toInsertMap())
          .eq('id', entry.id)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      await _cache?.enqueueMutation(OfflineMutation(
        id: const Uuid().v4(),
        userId: entry.userId,
        action: OfflineAction.updateLedgerEntry,
        payload: entry.toMap(),
        createdAt: DateTime.now(),
      ));
    }
  }

  Future<void> settleEntry(String id, {bool isSettled = true, String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid != null) {
      await _cache?.settleLocalLedgerEntry(id, uid, isSettled);
    }
    try {
      await _client
          .from('ledger_entries')
          .update({'is_settled': isSettled})
          .eq('id', id)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      if (uid != null) {
        await _cache?.enqueueMutation(OfflineMutation(
          id: const Uuid().v4(),
          userId: uid,
          action: OfflineAction.settleLedgerEntry,
          payload: {'id': id, 'isSettled': isSettled},
          createdAt: DateTime.now(),
        ));
      }
    }
  }

  Future<void> settleAllForPerson(String personId, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid != null) {
      await _cache?.settleAllLocalLedgerEntriesForPerson(personId, uid);
    }
    try {
      await _client
          .from('ledger_entries')
          .update({'is_settled': true})
          .eq('person_id', personId)
          .eq('is_settled', false)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      if (uid != null) {
        await _cache?.enqueueMutation(OfflineMutation(
          id: const Uuid().v4(),
          userId: uid,
          action: OfflineAction.settleAllLedgerEntriesForPerson,
          payload: {'personId': personId},
          createdAt: DateTime.now(),
        ));
      }
    }
  }

  Future<void> deleteEntry(String id, {String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid != null) {
      await _cache?.removeLocalLedgerEntry(id, uid);
    }
    try {
      await _client.from('ledger_entries').delete().eq('id', id).timeout(const Duration(seconds: 6));
    } catch (_) {
      if (uid != null) {
        await _cache?.enqueueMutation(OfflineMutation(
          id: const Uuid().v4(),
          userId: uid,
          action: OfflineAction.deleteLedgerEntry,
          payload: {'id': id},
          createdAt: DateTime.now(),
        ));
      }
    }
  }

  Future<void> resetLedger() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _cache?.cacheLedgerPeople(userId, []);
    await _cache?.cacheLedgerEntries(userId, []);
    await _client.from('ledger_entries').delete().eq('user_id', userId);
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
  return LedgerRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
  );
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
  final Map<String, Money> balances = {};
  // personId → oldest active entry date
  final Map<String, DateTime> oldestActive = {};
  // personId → most recent entry date (any status)
  final Map<String, DateTime> latestActivity = {};

  for (final entry in activeEntries) {
    final delta = entry.direction == LedgerDirection.owedToMe
        ? entry.amount
        : -entry.amount;
    balances[entry.personId] =
        (balances[entry.personId] ?? Money.zero) + delta;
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
            netBalance: balances[p.id] ?? Money.zero,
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

