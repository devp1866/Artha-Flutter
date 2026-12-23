part of 'offline_cache_service.dart';

extension OfflineCacheLedger on OfflineCacheService {
  Future<void> cacheLedgerPeople(
    String userId,
    List<LedgerPerson> people,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _ledgerPeople[userId] = List<LedgerPerson>.from(people);
        await db.replaceLedgerPeople(userId, people);
        await db.setMeta(userId, 'cached_ledger_people', '1');
        return;
      }

      final jsonList = people.map((p) => p.toMap()).toList();
      await _prefs.setString(_ledgerPeopleKey(userId), jsonEncode(jsonList));
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_ledger_people');
    }
  }

  List<LedgerPerson>? getCachedLedgerPeople(String userId) {
    try {
      if (_db != null) {
        final list = _ledgerPeople[userId];
        return list != null ? List<LedgerPerson>.from(list) : null;
      }

      final raw = _prefs.getString(_ledgerPeopleKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => LedgerPerson.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_ledger_people');
      return null;
    }
  }

  Future<void> cacheLedgerEntries(
    String userId,
    List<LedgerEntry> entries,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _ledgerEntries[userId] = List<LedgerEntry>.from(entries);
        await db.replaceLedgerEntries(userId, entries);
        await db.setMeta(userId, 'cached_ledger_entries', '1');
        return;
      }

      final jsonList = entries.map((e) => e.toMap()).toList();
      await _prefs.setString(_ledgerEntriesKey(userId), jsonEncode(jsonList));
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_ledger_entries');
    }
  }

  List<LedgerEntry>? getCachedLedgerEntries(String userId) {
    try {
      if (_db != null) {
        final list = _ledgerEntries[userId];
        return list != null ? List<LedgerEntry>.from(list) : null;
      }

      final raw = _prefs.getString(_ledgerEntriesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => LedgerEntry.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_ledger_entries');
      return null;
    }
  }

  Future<void> saveLocalLedgerEntry(LedgerEntry entry) async {
    final db = _db;
    if (db != null) {
      final entries =
          List<LedgerEntry>.from(_ledgerEntries[entry.userId] ?? []);
      final idx = entries.indexWhere((e) => e.id == entry.id);
      if (idx >= 0) {
        entries[idx] = entry;
      } else {
        entries.insert(0, entry);
      }
      _ledgerEntries[entry.userId] = entries;
      await db.upsertLedgerEntry(entry);
      await db.setMeta(entry.userId, 'cached_ledger_entries', '1');
      return;
    }

    final entries = getCachedLedgerEntries(entry.userId) ?? [];
    final idx = entries.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      entries[idx] = entry;
    } else {
      entries.insert(0, entry);
    }
    await cacheLedgerEntries(entry.userId, entries);
  }

  Future<void> settleLocalLedgerEntry(
    String id,
    String userId,
    bool isSettled,
  ) async {
    final db = _db;
    if (db != null) {
      final entries = _ledgerEntries[userId];
      if (entries != null) {
        final idx = entries.indexWhere((e) => e.id == id);
        if (idx >= 0) {
          entries[idx] = entries[idx].copyWith(isSettled: isSettled);
        }
      }
      await db.settleLedgerEntry(id, userId, isSettled);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    final idx = entries.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      entries[idx] = entries[idx].copyWith(isSettled: isSettled);
      await cacheLedgerEntries(userId, entries);
    }
  }

  Future<void> settleAllLocalLedgerEntriesForPerson(
    String personId,
    String userId,
  ) async {
    final db = _db;
    if (db != null) {
      final entries = _ledgerEntries[userId];
      if (entries != null) {
        for (var i = 0; i < entries.length; i++) {
          if (entries[i].personId == personId && !entries[i].isSettled) {
            entries[i] = entries[i].copyWith(isSettled: true);
          }
        }
      }
      await db.settleAllLedgerEntriesForPerson(personId, userId);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    bool changed = false;
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].personId == personId && !entries[i].isSettled) {
        entries[i] = entries[i].copyWith(isSettled: true);
        changed = true;
      }
    }
    if (changed) {
      await cacheLedgerEntries(userId, entries);
    }
  }

  Future<void> removeLocalLedgerEntry(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _ledgerEntries[userId]?.removeWhere((e) => e.id == id);
      await db.deleteLedgerEntry(id, userId);
      return;
    }

    final entries = getCachedLedgerEntries(userId);
    if (entries == null) return;
    entries.removeWhere((e) => e.id == id);
    await cacheLedgerEntries(userId, entries);
  }

  Future<void> saveLocalLedgerPerson(LedgerPerson person) async {
    final db = _db;
    if (db != null) {
      final people =
          List<LedgerPerson>.from(_ledgerPeople[person.userId] ?? []);
      final idx = people.indexWhere((p) => p.id == person.id);
      if (idx >= 0) {
        people[idx] = person;
      } else {
        people.add(person);
        people.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }
      _ledgerPeople[person.userId] = people;
      await db.upsertLedgerPerson(person);
      await db.setMeta(person.userId, 'cached_ledger_people', '1');
      return;
    }

    final people = getCachedLedgerPeople(person.userId) ?? [];
    final idx = people.indexWhere((p) => p.id == person.id);
    if (idx >= 0) {
      people[idx] = person;
    } else {
      people.add(person);
      people.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }
    await cacheLedgerPeople(person.userId, people);
  }

  Future<void> removeLocalLedgerPerson(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _ledgerPeople[userId]?.removeWhere((p) => p.id == id);
      await db.deleteLedgerPerson(id, userId);
      return;
    }

    final people = getCachedLedgerPeople(userId);
    if (people == null) return;
    people.removeWhere((p) => p.id == id);
    await cacheLedgerPeople(userId, people);
  }
}
