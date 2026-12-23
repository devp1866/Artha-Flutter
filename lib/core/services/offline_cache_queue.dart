part of 'offline_cache_service.dart';

extension OfflineCacheQueue on OfflineCacheService {
  OfflineMutation _mutationFromSqlRow(Map<String, Object?> row) =>
      OfflineMutation(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        action: OfflineAction.values.byName(row['action'] as String),
        payload: Map<String, dynamic>.from(
          jsonDecode(row['payload_json'] as String) as Map,
        ),
        createdAt: DateTime.parse(row['created_at'] as String),
      );

  FailedMutation _failedFromSqlRow(Map<String, Object?> row) => FailedMutation(
        mutation: _mutationFromSqlRow(row),
        errorMessage: row['error_message'] as String? ?? 'Unknown sync error',
        failedAt: DateTime.tryParse(row['failed_at'] as String? ?? '') ??
            DateTime.now(),
      );

  List<OfflineMutation> getPendingMutations(String userId) {
    try {
      if (_db != null) {
        return _queueCache.where((m) => m.userId == userId).toList();
      }

      final raw = _prefs.getString(OfflineCacheService._queueKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => OfflineMutation.fromMap(m as Map<String, dynamic>))
          .where((m) => m.userId == userId)
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_pending_mutations');
      return [];
    }
  }

  Future<void> enqueueMutation(OfflineMutation mutation) async {
    try {
      final db = _db;
      if (db != null) {
        final result = OfflineCacheService.coalesceQueue(_queueCache, mutation);
        final persisted = result.queue.firstWhere(
          (m) => m.id == mutation.id,
          orElse: () => mutation,
        );
        await db.transaction((txn) async {
          for (final oldId in result.removedIds) {
            await txn.delete(
              'offline_queue',
              where: 'id = ?',
              whereArgs: [oldId],
            );
          }
          await txn.insert(
            'offline_queue',
            {
              'id': persisted.id,
              'user_id': persisted.userId,
              'action': persisted.action.name,
              'payload_json': jsonEncode(persisted.payload),
              'created_at': persisted.createdAt.toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
        _queueCache = result.queue;
        return;
      }

      final raw = _prefs.getString(OfflineCacheService._queueKey);
      final List<dynamic> current =
          (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List) : [];
      final existing = current
          .map(
            (m) =>
                OfflineMutation.fromMap(Map<String, dynamic>.from(m as Map)),
          )
          .toList();
      final result = OfflineCacheService.coalesceQueue(existing, mutation);
      await _prefs.setString(
        OfflineCacheService._queueKey,
        jsonEncode(result.queue.map((m) => m.toMap()).toList()),
      );
    } catch (e) {
      throw OfflineQueueException(
        'Could not save your change to the offline queue. Please free device storage and try again.',
        e,
      );
    }
  }

  Future<void> removeMutation(String mutationId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.deleteQueueRow(mutationId);
        _queueCache = _queueCache.where((m) => m.id != mutationId).toList();
        return;
      }

      final raw = _prefs.getString(OfflineCacheService._queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['id'] == mutationId);
      await _prefs.setString(OfflineCacheService._queueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException('Could not update the offline sync queue.', e);
    }
  }

  Future<void> clearMutations(String userId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.clearQueueForUser(userId);
        _queueCache = _queueCache.where((m) => m.userId != userId).toList();
        return;
      }

      final raw = _prefs.getString(OfflineCacheService._queueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) => m['userId'] == userId);
      await _prefs.setString(OfflineCacheService._queueKey, jsonEncode(current));
    } catch (e) {
      throw OfflineQueueException('Could not clear the offline sync queue.', e);
    }
  }

  int getPendingCount(String userId) => getPendingMutations(userId).length;

  // Dead-Letter Vault & Last-Synced Tracking
  List<FailedMutation> getFailedMutations(String userId) {
    try {
      if (_db != null) {
        return _failedCache.where((f) => f.mutation.userId == userId).toList();
      }

      final raw = _prefs.getString(OfflineCacheService._failedQueueKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map(
            (m) => FailedMutation.fromMap(Map<String, dynamic>.from(m as Map)),
          )
          .where((f) => f.mutation.userId == userId)
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_failed_mutations');
      return [];
    }
  }

  int getFailedCount(String userId) => getFailedMutations(userId).length;

  Future<void> recordFailedMutation(
    OfflineMutation mutation,
    String errorMessage,
  ) async {
    try {
      final now = DateTime.now();
      final db = _db;
      if (db != null) {
        final next = FailedMutation(
          mutation: mutation,
          errorMessage: errorMessage,
          failedAt: now,
        );
        await db.upsertFailedRow(
          id: mutation.id,
          userId: mutation.userId,
          action: mutation.action.name,
          payload: mutation.payload,
          createdAt: mutation.createdAt,
          errorMessage: errorMessage,
          failedAt: now,
        );
        _failedCache = [
          next,
          ..._failedCache.where((f) => f.mutation.id != mutation.id),
        ];
        return;
      }

      final raw = _prefs.getString(OfflineCacheService._failedQueueKey);
      final List<dynamic> current =
          (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List) : [];
      current.removeWhere((m) {
        final mut = m['mutation'] as Map?;
        return mut != null && mut['id'] == mutation.id;
      });
      current.add(
        FailedMutation(
          mutation: mutation,
          errorMessage: errorMessage,
          failedAt: now,
        ).toMap(),
      );
      await _prefs.setString(
        OfflineCacheService._failedQueueKey,
        jsonEncode(current),
      );
    } catch (e) {
      throw OfflineQueueException(
        'Could not record failed sync item locally.',
        e,
      );
    }
  }

  Future<void> removeFailedMutation(String mutationId) async {
    try {
      final db = _db;
      if (db != null) {
        await db.deleteFailedRow(mutationId);
        _failedCache =
            _failedCache.where((f) => f.mutation.id != mutationId).toList();
        return;
      }

      final raw = _prefs.getString(OfflineCacheService._failedQueueKey);
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> current = jsonDecode(raw) as List;
      current.removeWhere((m) {
        final mut = m['mutation'] as Map?;
        return mut != null && mut['id'] == mutationId;
      });
      await _prefs.setString(
        OfflineCacheService._failedQueueKey,
        jsonEncode(current),
      );
    } catch (e) {
      throw OfflineQueueException(
        'Could not remove failed sync item locally.',
        e,
      );
    }
  }

  DateTime? getLastSyncedAt(String userId) {
    if (_db != null) {
      return _lastSyncedAt[userId];
    }
    final raw = _prefs.getString(OfflineCacheService._lastSyncedKey(userId));
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastSyncedAt(String userId, DateTime timestamp) async {
    final db = _db;
    if (db != null) {
      _lastSyncedAt[userId] = timestamp;
      await db.setMeta(
        userId,
        'last_synced_at',
        timestamp.toIso8601String(),
      );
      return;
    }
    await _prefs.setString(
      OfflineCacheService._lastSyncedKey(userId),
      timestamp.toIso8601String(),
    );
  }
}
