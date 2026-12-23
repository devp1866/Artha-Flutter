import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/offline_cache_service.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/money.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/subscription.dart';

class SubscriptionPriceChange {
  final Money previousAmount;
  final Money currentAmount;
  final DateTime? detectedAt;

  const SubscriptionPriceChange({
    required this.previousAmount,
    required this.currentAmount,
    this.detectedAt,
  });

  Money get delta => currentAmount - previousAmount;
  double get percentChange =>
      previousAmount.isPositive ? delta.ratioTo(previousAmount) * 100 : 0.0;
  bool get isIncrease => delta.isPositive;
}

class SubscriptionRepository implements ISubscriptionRepository {
  final SupabaseClient _client;
  final OfflineCacheService? _cache;

  SubscriptionRepository(this._client, [this._cache]);

  @override
  Future<List<Subscription>> fetchAll(String userId) async {
    try {
      final items = await fetchAllPaged<Subscription>(
        idOf: (s) => s.id,
        fetchPage: (from, to) async {
          final rows = await _client
              .from('subscriptions')
              .select()
              .eq('user_id', userId)
              .order('next_renewal_date', ascending: true)
              .order('id', ascending: true)
              .range(from, to)
              .timeout(const Duration(seconds: 5));
          return (rows as List)
              .map((r) => Subscription.fromMap(Map<String, dynamic>.from(r as Map)))
              .toList();
        },
      );
      await _cache?.cacheSubscriptions(userId, items);
      return items;
    } catch (_) {
      return _cache?.getCachedSubscriptions(userId) ?? [];
    }
  }

  @override
  Future<Subscription> insert(Subscription sub) async {
    final row = await _client
        .from('subscriptions')
        .insert(sub.toInsertMap())
        .select()
        .single();
    final created = Subscription.fromMap(Map<String, dynamic>.from(row));
    await _cache?.saveLocalSubscription(created);
    return created;
  }

  @override
  Future<Subscription> update(
    Subscription sub, {
    Money? previousAmount,
  }) async {
    final row = await _client
        .from('subscriptions')
        .update(sub.toInsertMap())
        .eq('id', sub.id)
        .select()
        .single();
    final updated = Subscription.fromMap(Map<String, dynamic>.from(row));
    await _cache?.saveLocalSubscription(
      updated,
      explicitPreviousAmount: previousAmount,
    );
    return updated;
  }

  @override
  Future<void> delete(String id, {String? userId}) async {
    final intId = id.hashCode & 0x7FFFFFFF;
    NotificationService().cancelReminder(intId);
    await _client.from('subscriptions').delete().eq('id', id);
    if (userId != null) {
      final current = _cache?.getCachedSubscriptions(userId);
      if (current != null) {
        await _cache?.cacheSubscriptions(
          userId,
          current.where((s) => s.id != id).toList(),
        );
      }
    }
  }
}

final subscriptionRepositoryProvider = Provider<ISubscriptionRepository>((ref) {
  return SubscriptionRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(offlineCacheServiceProvider),
  );
});

final subscriptionsProvider =
    AsyncNotifierProvider.autoDispose<SubscriptionsNotifier, List<Subscription>>(
  () => SubscriptionsNotifier(),
);

/// Detects subscription price hikes/drops by combining SQLite previous_amount
/// metadata and historical auto-logged subscription expenses.
final subscriptionPriceChangesProvider =
    Provider.autoDispose<Map<String, SubscriptionPriceChange>>((ref) {
  final subs = ref.watch(subscriptionsProvider).valueOrNull ?? const [];
  if (subs.isEmpty) return const {};

  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id;
  final cache = ref.watch(offlineCacheServiceProvider);
  final dbChanges = userId != null
      ? cache.getSubscriptionPriceChanges(userId)
      : const <String, ({Money previousAmount, DateTime? changedAt})>{};
  final allExpenses =
      ref.watch(allExpensesProvider).valueOrNull ?? const <Expense>[];

  return computeSubscriptionPriceChanges(
    subs: subs,
    cachedChanges: dbChanges,
    historicalExpenses: allExpenses,
  );
});

/// Pure helper computing subscription price-change alerts for UI & tests.
Map<String, SubscriptionPriceChange> computeSubscriptionPriceChanges({
  required List<Subscription> subs,
  required Map<String, ({Money previousAmount, DateTime? changedAt})>
      cachedChanges,
  required List<Expense> historicalExpenses,
}) {
  final result = <String, SubscriptionPriceChange>{};

  for (final sub in subs) {
    final cached = cachedChanges[sub.id];
    if (cached != null && sub.amount != cached.previousAmount) {
      result[sub.id] = SubscriptionPriceChange(
        previousAmount: cached.previousAmount,
        currentAmount: sub.amount,
        detectedAt: cached.changedAt,
      );
      continue;
    }

    // Fallback: compare against most recent auto-logged expense for this subscription
    final marker = 'subscription: ${sub.name.toLowerCase()}';
    final matching = historicalExpenses
        .where((e) => (e.note ?? '').toLowerCase().startsWith(marker))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (matching.isNotEmpty) {
      final lastBilled = matching.first.amount;
      if (sub.amount != lastBilled) {
        result[sub.id] = SubscriptionPriceChange(
          previousAmount: lastBilled,
          currentAmount: sub.amount,
          detectedAt: matching.first.date,
        );
      }
    }
  }

  return result;
}

class SubscriptionsNotifier
    extends AutoDisposeAsyncNotifier<List<Subscription>> {
  @override
  Future<List<Subscription>> build() async {
    final repo = ref.watch(subscriptionRepositoryProvider);
    final client = ref.watch(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];

    final subs = await repo.fetchAll(userId);
    _scheduleNotifications(subs);
    return subs;
  }

  void _scheduleNotifications(List<Subscription> subs) {
    final notifService = NotificationService();
    for (final sub in subs) {
      if (sub.isActive) {
        notifService.scheduleRenewalReminder(
          id: sub.notificationId,
          title: 'Subscription Renewal',
          name: sub.name,
          renewalDate: sub.nextRenewalDate,
        );
      } else {
        notifService.cancelReminder(sub.notificationId);
      }
    }
  }

  Future<void> addSubscription(Subscription sub) async {
    final repo = ref.read(subscriptionRepositoryProvider);
    final newSub = await repo.insert(sub);

    if (state.value != null) {
      final list = List<Subscription>.from(state.value!);
      list.add(newSub);
      list.sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));
      state = AsyncData(list);
      _scheduleNotifications(list);
    } else {
      ref.invalidateSelf();
    }
  }

  Future<void> updateSubscription(Subscription sub) async {
    final prior = state.valueOrNull
        ?.where((s) => s.id == sub.id)
        .firstOrNull;
    final previousAmount = prior != null && prior.amount != sub.amount
        ? prior.amount
        : null;

    final repo = ref.read(subscriptionRepositoryProvider);
    final updatedSub = await repo.update(sub, previousAmount: previousAmount);

    if (state.value != null) {
      final list = state.value!
          .map((e) => e.id == updatedSub.id ? updatedSub : e)
          .toList();
      list.sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));
      state = AsyncData(list);
      _scheduleNotifications(list);
    } else {
      ref.invalidateSelf();
    }
  }

  Future<void> toggleActive(Subscription sub) async {
    final updated = sub.copyWith(isActive: !sub.isActive);
    await updateSubscription(updated);
  }
}
