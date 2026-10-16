import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/services/notification_service.dart';
import '../models/subscription.dart';

class SubscriptionRepository {
  final SupabaseClient _client;
  SubscriptionRepository(this._client);

  Future<List<Subscription>> fetchAll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'cached_subscriptions_$userId';

    try {
      final rows = await _client
          .from('subscriptions')
          .select()
          .eq('user_id', userId)
          .order('next_renewal_date', ascending: true)
          .timeout(const Duration(seconds: 5));

      final items = (rows as List).map((r) => Subscription.fromMap(r)).toList();
      await prefs.setString(cacheKey, jsonEncode(rows));
      return items;
    } catch (_) {
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((r) => Subscription.fromMap(r)).toList();
      }
      return [];
    }
  }

  Future<Subscription> insert(Subscription sub) async {
    final row = await _client
        .from('subscriptions')
        .insert(sub.toInsertMap())
        .select()
        .single();
    return Subscription.fromMap(row);
  }

  Future<Subscription> update(Subscription sub) async {
    final row = await _client
        .from('subscriptions')
        .update(sub.toInsertMap())
        .eq('id', sub.id)
        .select()
        .single();
    return Subscription.fromMap(row);
  }

  Future<void> delete(String id) async {
    final intId = id.hashCode & 0x7FFFFFFF;
    NotificationService().cancelReminder(intId);
    await _client.from('subscriptions').delete().eq('id', id);
  }
}

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SubscriptionRepository(ref.watch(supabaseClientProvider));
});

final subscriptionsProvider = AsyncNotifierProvider.autoDispose<SubscriptionsNotifier, List<Subscription>>(() {
  return SubscriptionsNotifier();
});

class SubscriptionsNotifier extends AutoDisposeAsyncNotifier<List<Subscription>> {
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
    final repo = ref.read(subscriptionRepositoryProvider);
    final updatedSub = await repo.update(sub);
    
    if (state.value != null) {
      final list = state.value!.map((e) => e.id == updatedSub.id ? updatedSub : e).toList();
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
