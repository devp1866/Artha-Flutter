part of 'artha_local_db.dart';

extension ArthaLocalDbMetaDao on ArthaLocalDb {
  // Custom Categories & Tags
  Future<void> replaceCustomCategories(
    String userId,
    List<CustomCategory> categories,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'custom_categories',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final c in categories) {
        batch.insert(
          'custom_categories',
          _customCategoryToRow(c),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertCustomCategory(CustomCategory category) async {
    await _db.insert(
      'custom_categories',
      _customCategoryToRow(category),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCustomCategory(String id, String userId) async {
    await _db.delete(
      'custom_categories',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<CustomCategory>> getCustomCategories(String userId) async {
    final rows = await _db.query(
      'custom_categories',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(_customCategoryFromRow).toList();
  }

  Future<void> replaceTags(String userId, List<Tag> tags) async {
    await _db.transaction((txn) async {
      await txn.delete('tags', where: 'user_id = ?', whereArgs: [userId]);
      final batch = txn.batch();
      for (final t in tags) {
        batch.insert(
          'tags',
          _tagToRow(t),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertTag(Tag tag) async {
    await _db.insert(
      'tags',
      _tagToRow(tag),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTag(String id, String userId) async {
    await _db.delete(
      'tags',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<Tag>> getTags(String userId) async {
    final rows = await _db.query(
      'tags',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(_tagFromRow).toList();
  }

  // Recurring Expenses & Subscriptions
  Future<void> replaceRecurringExpenses(
    String userId,
    List<RecurringExpense> items,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'recurring_expenses',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final item in items) {
        batch.insert(
          'recurring_expenses',
          _recurringToRow(item),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertRecurringExpense(RecurringExpense item) async {
    await _db.insert(
      'recurring_expenses',
      _recurringToRow(item),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRecurringExpense(String id, String userId) async {
    await _db.delete(
      'recurring_expenses',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<RecurringExpense>> getRecurringExpenses(String userId) async {
    final rows = await _db.query(
      'recurring_expenses',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'next_date ASC',
    );
    return rows.map(_recurringFromRow).toList();
  }

  /// Replaces cached subscriptions while preserving local `previous_amount`
  /// history whenever an amount change is detected between updates.
  Future<void> replaceSubscriptions(
    String userId,
    List<Subscription> items,
  ) async {
    await _db.transaction((txn) async {
      final existingRows = await txn.query(
        'subscriptions',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final priorById = {
        for (final r in existingRows) r['id'] as String: r,
      };

      await txn.delete(
        'subscriptions',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      final batch = txn.batch();
      for (final s in items) {
        final prevRow = priorById[s.id];
        Money? prevAmount = prevRow?['previous_amount'] != null
            ? Money.fromMinorUnits((prevRow!['previous_amount'] as num).toInt())
            : null;
        DateTime? changedAt = prevRow?['amount_changed_at'] != null
            ? DateTime.tryParse(prevRow!['amount_changed_at'] as String)
            : null;

        final oldStoredAmount = prevRow?['amount'] != null
            ? Money.fromMinorUnits((prevRow!['amount'] as num).toInt())
            : null;
        if (oldStoredAmount != null && oldStoredAmount != s.amount) {
          prevAmount = oldStoredAmount;
          changedAt = DateTime.now();
        }

        batch.insert(
          'subscriptions',
          _subscriptionToRow(
            s,
            previousAmount: prevAmount,
            amountChangedAt: changedAt,
          ),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertSubscription(
    Subscription sub, {
    Money? explicitPreviousAmount,
  }) async {
    final existing = await _db.query(
      'subscriptions',
      where: 'id = ?',
      whereArgs: [sub.id],
      limit: 1,
    );
    Money? prevAmount = explicitPreviousAmount;
    DateTime? changedAt =
        explicitPreviousAmount != null ? DateTime.now() : null;

    if (prevAmount == null && existing.isNotEmpty) {
      final row = existing.first;
      final oldAmt = Money.fromMinorUnits((row['amount'] as num).toInt());
      if (oldAmt != sub.amount) {
        prevAmount = oldAmt;
        changedAt = DateTime.now();
      } else {
        prevAmount = row['previous_amount'] != null
            ? Money.fromMinorUnits((row['previous_amount'] as num).toInt())
            : null;
        changedAt = row['amount_changed_at'] != null
            ? DateTime.tryParse(row['amount_changed_at'] as String)
            : null;
      }
    }

    await _db.insert(
      'subscriptions',
      _subscriptionToRow(
        sub,
        previousAmount: prevAmount,
        amountChangedAt: changedAt,
      ),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Subscription>> getSubscriptions(String userId) async {
    final rows = await _db.query(
      'subscriptions',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'next_renewal_date ASC',
    );
    return rows.map(_subscriptionFromRow).toList();
  }

  Future<Map<String, ({Money previousAmount, DateTime? changedAt})>>
      getSubscriptionPriceChanges(String userId) async {
    final rows = await _db.query(
      'subscriptions',
      columns: ['id', 'amount', 'previous_amount', 'amount_changed_at'],
      where: 'user_id = ? AND previous_amount IS NOT NULL',
      whereArgs: [userId],
    );
    final result = <String, ({Money previousAmount, DateTime? changedAt})>{};
    for (final r in rows) {
      final prev = Money.fromMinorUnits((r['previous_amount'] as num).toInt());
      final curr = Money.fromMinorUnits((r['amount'] as num).toInt());
      if (curr != prev) {
        result[r['id'] as String] = (
          previousAmount: prev,
          changedAt: r['amount_changed_at'] != null
              ? DateTime.tryParse(r['amount_changed_at'] as String)
              : null,
        );
      }
    }
    return result;
  }

  // Offline Queue & Dead-Letter Vault
  Future<List<Map<String, Object?>>> getAllQueueRows() =>
      _db.query('offline_queue', orderBy: 'created_at ASC');

  Future<void> insertQueueRow({
    required String id,
    required String userId,
    required String action,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
  }) async {
    await _db.insert(
      'offline_queue',
      {
        'id': id,
        'user_id': userId,
        'action': action,
        'payload_json': jsonEncode(payload),
        'created_at': createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteQueueRow(String mutationId) async {
    await _db.delete(
      'offline_queue',
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  Future<void> clearQueueForUser(String userId) async {
    await _db.delete(
      'offline_queue',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  Future<List<Map<String, Object?>>> getAllFailedRows() =>
      _db.query('failed_mutations', orderBy: 'failed_at DESC');

  Future<void> upsertFailedRow({
    required String id,
    required String userId,
    required String action,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
    required String errorMessage,
    required DateTime failedAt,
  }) async {
    await _db.insert(
      'failed_mutations',
      {
        'id': id,
        'user_id': userId,
        'action': action,
        'payload_json': jsonEncode(payload),
        'created_at': createdAt.toIso8601String(),
        'error_message': errorMessage,
        'failed_at': failedAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteFailedRow(String mutationId) async {
    await _db.delete(
      'failed_mutations',
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  // Sync Metadata & Complete GDPR User Purge
  Future<String?> getMeta(String userId, String key) async {
    final rows = await _db.query(
      'sync_meta',
      columns: ['meta_value'],
      where: 'user_id = ? AND meta_key = ?',
      whereArgs: [userId, key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['meta_value'] as String?;
  }

  Future<void> setMeta(String userId, String key, String value) async {
    await _db.insert(
      'sync_meta',
      {
        'user_id': userId,
        'meta_key': key,
        'meta_value': value,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> getAllMetaForUser(String userId) async {
    final rows = await _db.query(
      'sync_meta',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return {
      for (final r in rows) r['meta_key'] as String: r['meta_value'] as String,
    };
  }

  Future<void> clearUserData(String userId) async {
    const userTables = [
      'expenses',
      'incomes',
      'accounts',
      'ledger_people',
      'ledger_entries',
      'custom_categories',
      'tags',
      'recurring_expenses',
      'subscriptions',
      'offline_queue',
      'failed_mutations',
      'sync_meta',
    ];
    await _db.transaction((txn) async {
      for (final table in userTables) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
    });
  }
}
