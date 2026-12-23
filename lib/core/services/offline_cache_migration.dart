part of 'offline_cache_service.dart';

extension OfflineCacheMigration on OfflineCacheService {
  /// Atomically migrates legacy [SharedPreferences] blobs for [userId] into
  /// SQLite once and cleans up the legacy keys.
  Future<void> migrateLegacyPrefsIfNeeded(String userId) async {
    final db = _db;
    if (db == null) return;
    if (await db.getMeta(userId, OfflineCacheService._migrationFlagKey) == '1') {
      return;
    }

    final legacyKeysToRemove = <String>[];
    final expensesById = <String, Expense>{};
    final seededMonths = <String>{};
    var hasAllExpenses = false;

    final allRaw = _prefs.getString(_allExpensesKey(userId));
    if (allRaw != null && allRaw.isNotEmpty) {
      hasAllExpenses = true;
      for (final item in _safeDecodeList(allRaw)) {
        try {
          final e = Expense.fromMap(item);
          expensesById[e.id] = e;
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_all_expense');
        }
      }
      legacyKeysToRemove.add(_allExpensesKey(userId));
    }

    final monthlyPrefix = 'artha_cache_expenses_${userId}_';
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(monthlyPrefix)) continue;
      legacyKeysToRemove.add(key);
      final raw = _prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      final suffix = key.substring(monthlyPrefix.length);
      final parts = suffix.split('_');
      if (parts.length == 2) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (y != null && m != null) {
          seededMonths.add('$y-${m.toString().padLeft(2, '0')}');
        }
      }
      for (final item in _safeDecodeList(raw)) {
        try {
          final e = Expense.fromMap(item);
          expensesById[e.id] = e;
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_monthly_expense');
        }
      }
    }

    List<LedgerPerson>? people;
    final peopleRaw = _prefs.getString(_ledgerPeopleKey(userId));
    if (peopleRaw != null) {
      legacyKeysToRemove.add(_ledgerPeopleKey(userId));
      people = [];
      for (final item in _safeDecodeList(peopleRaw)) {
        try {
          people.add(LedgerPerson.fromMap(item));
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_ledger_person');
        }
      }
    }

    List<LedgerEntry>? entries;
    final entriesRaw = _prefs.getString(_ledgerEntriesKey(userId));
    if (entriesRaw != null) {
      legacyKeysToRemove.add(_ledgerEntriesKey(userId));
      entries = [];
      for (final item in _safeDecodeList(entriesRaw)) {
        try {
          entries.add(LedgerEntry.fromMap(item));
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_ledger_entry');
        }
      }
    }

    List<CustomCategory>? categories;
    final catRaw = _prefs.getString(_customCategoriesKey(userId));
    if (catRaw != null) {
      legacyKeysToRemove.add(_customCategoriesKey(userId));
      categories = [];
      for (final item in _safeDecodeList(catRaw)) {
        try {
          categories.add(CustomCategory.fromMap(item));
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_category');
        }
      }
    }

    List<Tag>? tags;
    final tagsRaw = _prefs.getString(_tagsKey(userId));
    if (tagsRaw != null) {
      legacyKeysToRemove.add(_tagsKey(userId));
      tags = [];
      for (final item in _safeDecodeList(tagsRaw)) {
        try {
          tags.add(Tag.fromMap(item));
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_tag');
        }
      }
    }

    List<RecurringExpense>? recurring;
    final recurringKey = 'cached_recurring_expenses_$userId';
    final recurringRaw = _prefs.getString(recurringKey);
    if (recurringRaw != null) {
      legacyKeysToRemove.add(recurringKey);
      recurring = [];
      for (final item in _safeDecodeList(recurringRaw)) {
        try {
          recurring.add(RecurringExpense.fromMap(item));
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_recurring');
        }
      }
    }

    final lastSyncedRaw =
        _prefs.getString(OfflineCacheService._lastSyncedKey(userId));
    if (lastSyncedRaw != null) {
      legacyKeysToRemove.add(OfflineCacheService._lastSyncedKey(userId));
    }

    // Queue & failed queue entries belonging to this user
    final userQueue = <OfflineMutation>[];
    final remainingQueueMaps = <Map<String, dynamic>>[];
    final queueRaw = _prefs.getString(OfflineCacheService._queueKey);
    if (queueRaw != null && queueRaw.isNotEmpty) {
      for (final item in _safeDecodeList(queueRaw)) {
        try {
          final mut = OfflineMutation.fromMap(item);
          if (mut.userId == userId) {
            userQueue.add(mut);
          } else {
            remainingQueueMaps.add(item);
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_queue_item');
        }
      }
    }

    final userFailed = <FailedMutation>[];
    final remainingFailedMaps = <Map<String, dynamic>>[];
    final failedRaw = _prefs.getString(OfflineCacheService._failedQueueKey);
    if (failedRaw != null && failedRaw.isNotEmpty) {
      for (final item in _safeDecodeList(failedRaw)) {
        try {
          final fm = FailedMutation.fromMap(item);
          if (fm.mutation.userId == userId) {
            userFailed.add(fm);
          } else {
            remainingFailedMaps.add(item);
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'offline_cache.migrate_failed_item');
        }
      }
    }

    await db.transaction((txn) async {
      final batch = txn.batch();

      for (final e in expensesById.values) {
        batch.insert(
          'expenses',
          ArthaLocalDb.expenseToRow(e),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      if (hasAllExpenses) {
        batch.insert(
          'sync_meta',
          {'user_id': userId, 'meta_key': 'cached_all', 'meta_value': '1'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final ym in seededMonths) {
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ym_$ym',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (people != null) {
        for (final pItem in people) {
          batch.insert(
            'ledger_people',
            ArthaLocalDb.ledgerPersonToRow(pItem),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ledger_people',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (entries != null) {
        for (final entry in entries) {
          batch.insert(
            'ledger_entries',
            ArthaLocalDb.ledgerEntryToRow(entry),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_ledger_entries',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (categories != null) {
        for (final c in categories) {
          batch.insert(
            'custom_categories',
            ArthaLocalDb.customCategoryToRow(c),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_categories',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (tags != null) {
        for (final t in tags) {
          batch.insert(
            'tags',
            ArthaLocalDb.tagToRow(t),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {'user_id': userId, 'meta_key': 'cached_tags', 'meta_value': '1'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (recurring != null) {
        for (final r in recurring) {
          batch.insert(
            'recurring_expenses',
            ArthaLocalDb.recurringToRow(r),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'cached_recurring',
            'meta_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (lastSyncedRaw != null) {
        batch.insert(
          'sync_meta',
          {
            'user_id': userId,
            'meta_key': 'last_synced_at',
            'meta_value': lastSyncedRaw,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final m in userQueue) {
        batch.insert(
          'offline_queue',
          {
            'id': m.id,
            'user_id': m.userId,
            'action': m.action.name,
            'payload_json': jsonEncode(m.payload),
            'created_at': m.createdAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      for (final f in userFailed) {
        batch.insert(
          'failed_mutations',
          {
            'id': f.mutation.id,
            'user_id': f.mutation.userId,
            'action': f.mutation.action.name,
            'payload_json': jsonEncode(f.mutation.payload),
            'created_at': f.mutation.createdAt.toIso8601String(),
            'error_message': f.errorMessage,
            'failed_at': f.failedAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      batch.insert(
        'sync_meta',
        {
          'user_id': userId,
          'meta_key': OfflineCacheService._migrationFlagKey,
          'meta_value': '1',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await batch.commit(noResult: true);
    });

    // Purge bloated legacy cache entries from SharedPreferences
    for (final key in legacyKeysToRemove) {
      await _prefs.remove(key);
    }
    if (queueRaw != null) {
      if (remainingQueueMaps.isEmpty) {
        await _prefs.remove(OfflineCacheService._queueKey);
      } else {
        await _prefs.setString(
          OfflineCacheService._queueKey,
          jsonEncode(remainingQueueMaps),
        );
      }
    }
    if (failedRaw != null) {
      if (remainingFailedMaps.isEmpty) {
        await _prefs.remove(OfflineCacheService._failedQueueKey);
      } else {
        await _prefs.setString(
          OfflineCacheService._failedQueueKey,
          jsonEncode(remainingFailedMaps),
        );
      }
    }

    await _warmGlobalQueues();
  }
}
