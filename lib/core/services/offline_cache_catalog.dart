part of 'offline_cache_service.dart';

extension OfflineCacheCatalog on OfflineCacheService {
  // Custom Categories
  Future<void> cacheCustomCategories(
    String userId,
    List<CustomCategory> categories,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _customCategories[userId] = List<CustomCategory>.from(categories);
        await db.replaceCustomCategories(userId, categories);
        await db.setMeta(userId, 'cached_categories', '1');
        return;
      }

      final jsonList = categories.map((c) => c.toMap()).toList();
      await _prefs.setString(
        _customCategoriesKey(userId),
        jsonEncode(jsonList),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_categories');
    }
  }

  List<CustomCategory>? getCachedCustomCategories(String userId) {
    try {
      if (_db != null) {
        final list = _customCategories[userId];
        return list != null ? List<CustomCategory>.from(list) : null;
      }

      final raw = _prefs.getString(_customCategoriesKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => CustomCategory.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_categories');
      return null;
    }
  }

  Future<void> saveLocalCustomCategory(CustomCategory category) async {
    final db = _db;
    if (db != null) {
      final categories =
          List<CustomCategory>.from(_customCategories[category.userId] ?? []);
      final idx = categories.indexWhere(
        (c) =>
            c.id == category.id ||
            c.name.toLowerCase() == category.name.toLowerCase(),
      );
      if (idx >= 0) {
        categories[idx] = category;
      } else {
        categories.add(category);
      }
      _customCategories[category.userId] = categories;
      await db.upsertCustomCategory(category);
      await db.setMeta(category.userId, 'cached_categories', '1');
      return;
    }

    final categories = getCachedCustomCategories(category.userId) ?? [];
    final idx = categories.indexWhere(
      (c) =>
          c.id == category.id ||
          c.name.toLowerCase() == category.name.toLowerCase(),
    );
    if (idx >= 0) {
      categories[idx] = category;
    } else {
      categories.add(category);
    }
    await cacheCustomCategories(category.userId, categories);
  }

  Future<void> removeLocalCustomCategory(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _customCategories[userId]?.removeWhere((c) => c.id == id);
      await db.deleteCustomCategory(id, userId);
      return;
    }

    final categories = getCachedCustomCategories(userId);
    if (categories == null) return;
    categories.removeWhere((c) => c.id == id);
    await cacheCustomCategories(userId, categories);
  }

  // Tags
  Future<void> cacheTags(String userId, List<Tag> tags) async {
    try {
      final db = _db;
      if (db != null) {
        _tags[userId] = List<Tag>.from(tags);
        await db.replaceTags(userId, tags);
        await db.setMeta(userId, 'cached_tags', '1');
        return;
      }

      final jsonList = tags.map((t) => t.toMap()).toList();
      await _prefs.setString(_tagsKey(userId), jsonEncode(jsonList));
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_tags');
    }
  }

  List<Tag>? getCachedTags(String userId) {
    try {
      if (_db != null) {
        final list = _tags[userId];
        return list != null ? List<Tag>.from(list) : null;
      }

      final raw = _prefs.getString(_tagsKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((m) => Tag.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_tags');
      return null;
    }
  }

  Future<void> saveLocalTag(Tag tag) async {
    final db = _db;
    if (db != null) {
      final tags = List<Tag>.from(_tags[tag.userId] ?? []);
      final idx = tags.indexWhere(
        (t) => t.id == tag.id || t.name.toLowerCase() == tag.name.toLowerCase(),
      );
      if (idx >= 0) {
        tags[idx] = tag;
      } else {
        tags.add(tag);
        tags.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }
      _tags[tag.userId] = tags;
      await db.upsertTag(tag);
      await db.setMeta(tag.userId, 'cached_tags', '1');
      return;
    }

    final tags = getCachedTags(tag.userId) ?? [];
    final idx = tags.indexWhere(
      (t) => t.id == tag.id || t.name.toLowerCase() == tag.name.toLowerCase(),
    );
    if (idx >= 0) {
      tags[idx] = tag;
    } else {
      tags.add(tag);
      tags.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    await cacheTags(tag.userId, tags);
  }

  Future<void> removeLocalTag(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _tags[userId]?.removeWhere((t) => t.id == id);
      await db.deleteTag(id, userId);
      return;
    }

    final tags = getCachedTags(userId);
    if (tags == null) return;
    tags.removeWhere((t) => t.id == id);
    await cacheTags(userId, tags);
  }

  // Recurring Expenses & Subscriptions + Price Change History
  Future<void> cacheRecurringExpenses(
    String userId,
    List<RecurringExpense> items,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _recurringExpenses[userId] = List<RecurringExpense>.from(items);
        await db.replaceRecurringExpenses(userId, items);
        await db.setMeta(userId, 'cached_recurring', '1');
        return;
      }

      await _prefs.setString(
        'cached_recurring_expenses_$userId',
        jsonEncode(items.map((r) => r.toMap()).toList()),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_recurring');
    }
  }

  List<RecurringExpense>? getCachedRecurringExpenses(String userId) {
    try {
      if (_db != null) {
        final list = _recurringExpenses[userId];
        return list != null ? List<RecurringExpense>.from(list) : null;
      }

      final raw = _prefs.getString('cached_recurring_expenses_$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map(
            (r) => RecurringExpense.fromMap(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_recurring');
      return null;
    }
  }

  Future<void> saveLocalRecurringExpense(RecurringExpense item) async {
    final list = List<RecurringExpense>.from(
      getCachedRecurringExpenses(item.userId) ?? [],
    );
    final idx = list.indexWhere((r) => r.id == item.id);
    if (idx >= 0) {
      list[idx] = item;
    } else {
      list.add(item);
      list.sort((a, b) => a.nextDate.compareTo(b.nextDate));
    }
    final db = _db;
    if (db != null) {
      _recurringExpenses[item.userId] = list;
      await db.upsertRecurringExpense(item);
      await db.setMeta(item.userId, 'cached_recurring', '1');
      return;
    }
    await cacheRecurringExpenses(item.userId, list);
  }

  Future<void> removeLocalRecurringExpense(String id, String userId) async {
    final db = _db;
    if (db != null) {
      _recurringExpenses[userId]?.removeWhere((r) => r.id == id);
      await db.deleteRecurringExpense(id, userId);
      return;
    }
    final list = getCachedRecurringExpenses(userId);
    if (list == null) return;
    list.removeWhere((r) => r.id == id);
    await cacheRecurringExpenses(userId, list);
  }

  Future<void> cacheSubscriptions(
    String userId,
    List<Subscription> items,
  ) async {
    try {
      final db = _db;
      if (db != null) {
        _subscriptions[userId] = List<Subscription>.from(items);
        await db.replaceSubscriptions(userId, items);
        await db.setMeta(userId, 'cached_subscriptions', '1');
        _subscriptionPriceChanges[userId] =
            await db.getSubscriptionPriceChanges(userId);
        return;
      }

      await _prefs.setString(
        'cached_subscriptions_$userId',
        jsonEncode(items.map((s) => s.toMap()).toList()),
      );
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.cache_subscriptions');
    }
  }

  List<Subscription>? getCachedSubscriptions(String userId) {
    try {
      if (_db != null) {
        final list = _subscriptions[userId];
        return list != null ? List<Subscription>.from(list) : null;
      }

      final raw = _prefs.getString('cached_subscriptions_$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((s) => Subscription.fromMap(Map<String, dynamic>.from(s as Map)))
          .toList();
    } catch (e, st) {
      reportNonFatal(e, st, 'offline_cache.get_subscriptions');
      return null;
    }
  }

  Future<void> saveLocalSubscription(
    Subscription sub, {
    Money? explicitPreviousAmount,
  }) async {
    final db = _db;
    if (db != null) {
      final list = List<Subscription>.from(_subscriptions[sub.userId] ?? []);
      final idx = list.indexWhere((s) => s.id == sub.id);
      if (idx >= 0) {
        list[idx] = sub;
      } else {
        list.add(sub);
      }
      list.sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));
      _subscriptions[sub.userId] = list;
      await db.upsertSubscription(
        sub,
        explicitPreviousAmount: explicitPreviousAmount,
      );
      await db.setMeta(sub.userId, 'cached_subscriptions', '1');
      _subscriptionPriceChanges[sub.userId] =
          await db.getSubscriptionPriceChanges(sub.userId);
      return;
    }

    final list = getCachedSubscriptions(sub.userId) ?? [];
    final idx = list.indexWhere((s) => s.id == sub.id);
    if (idx >= 0) {
      list[idx] = sub;
    } else {
      list.add(sub);
    }
    await cacheSubscriptions(sub.userId, list);
  }

  Map<String, ({Money previousAmount, DateTime? changedAt})>
      getSubscriptionPriceChanges(String userId) {
    return _subscriptionPriceChanges[userId] ?? const {};
  }
}
