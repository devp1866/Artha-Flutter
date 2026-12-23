part of 'artha_local_db.dart';

extension ArthaLocalDbLedgerDao on ArthaLocalDb {
  Future<void> replaceLedgerPeople(
    String userId,
    List<LedgerPerson> people,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'ledger_people',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final person in people) {
        batch.insert(
          'ledger_people',
          _ledgerPersonToRow(person),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertLedgerPerson(LedgerPerson person) async {
    await _db.insert(
      'ledger_people',
      _ledgerPersonToRow(person),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteLedgerPerson(String id, String userId) async {
    await _db.delete(
      'ledger_people',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<LedgerPerson>> getLedgerPeople(String userId) async {
    final rows = await _db.query(
      'ledger_people',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(_ledgerPersonFromRow).toList();
  }

  Future<void> replaceLedgerEntries(
    String userId,
    List<LedgerEntry> entries,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'ledger_entries',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final entry in entries) {
        batch.insert(
          'ledger_entries',
          _ledgerEntryToRow(entry),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertLedgerEntry(LedgerEntry entry) async {
    await _db.insert(
      'ledger_entries',
      _ledgerEntryToRow(entry),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> settleLedgerEntry(
    String id,
    String userId,
    bool isSettled,
  ) async {
    await _db.update(
      'ledger_entries',
      {'is_settled': isSettled ? 1 : 0},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<void> settleAllLedgerEntriesForPerson(
    String personId,
    String userId,
  ) async {
    await _db.update(
      'ledger_entries',
      {'is_settled': 1},
      where: 'person_id = ? AND user_id = ? AND is_settled = 0',
      whereArgs: [personId, userId],
    );
  }

  Future<void> deleteLedgerEntry(String id, String userId) async {
    await _db.delete(
      'ledger_entries',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<LedgerEntry>> getLedgerEntries(String userId) async {
    final rows = await _db.query(
      'ledger_entries',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'entry_date DESC, created_at DESC',
    );
    return rows.map(_ledgerEntryFromRow).toList();
  }
}
