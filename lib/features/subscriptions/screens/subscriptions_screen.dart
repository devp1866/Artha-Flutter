import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../providers/subscription_provider.dart';
import '../models/subscription.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/providers/currency_provider.dart';

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subsAsync = ref.watch(subscriptionsProvider);
    final currencyCode = ref.watch(currencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Subscriptions'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push(AppRoutes.addSubscription),
        backgroundColor: context.appColors.primaryContainer,
        child: Icon(Icons.add_rounded, color: context.appColors.onPrimaryContainer),
      ),
      body: subsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Unable to load subscriptions.\nPlease pull down to retry.', textAlign: TextAlign.center, style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant))),
        data: (subs) {
          if (subs.isEmpty) {
            return _EmptySubscriptions();
          }

          final activeSubs = subs.where((s) => s.isActive).toList();
          final inactiveSubs = subs.where((s) => !s.isActive).toList();
          
          final totalMonthlyCost = activeSubs.fold(0.0, (sum, s) => sum + s.monthlyCost);

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              // Summary Card
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLow,
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(color: context.appColors.surfaceContainerHighest),
                ),
                child: Column(
                  children: [
                    Text(
                      'Total monthly cost',
                      style: AppTextStyles.labelCaps(color: context.appColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatCurrency(totalMonthlyCost, currencyCode),
                      style: AppTextStyles.headlineLg(color: context.appColors.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              if (activeSubs.isNotEmpty) ...[
                Text('Active Subscriptions', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                const SizedBox(height: AppSpacing.sm),
                ...activeSubs.map((s) => _SubscriptionCard(subscription: s, ref: ref, currencyCode: currencyCode)),
                const SizedBox(height: AppSpacing.lg),
              ],

              if (inactiveSubs.isNotEmpty) ...[
                Text('Inactive', style: AppTextStyles.titleMd(color: context.appColors.onSurfaceVariant)),
                const SizedBox(height: AppSpacing.sm),
                ...inactiveSubs.map((s) => _SubscriptionCard(subscription: s, ref: ref, currencyCode: currencyCode)),
              ],

              if (activeSubs.isEmpty && inactiveSubs.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xxl),
                  child: EmptyStateWidget(
                    icon: Icons.event_repeat_rounded,
                    title: 'No Subscriptions',
                    subtitle: 'Add your recurring subscriptions to keep track of them here.',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final Subscription subscription;
  final WidgetRef ref;
  final String currencyCode;

  const _SubscriptionCard({required this.subscription, required this.ref, required this.currencyCode});

  @override
  Widget build(BuildContext context) {
    final cat = ref.watch(categoryProvider.notifier).byId(subscription.categoryId);
    
    final daysUntil = subscription.nextRenewalDate.difference(DateTime.now()).inDays;
    final String renewalText;
    Color urgencyColor = context.appColors.onSurfaceVariant;
    
    if (daysUntil < 0) {
      renewalText = 'Overdue';
      urgencyColor = context.appColors.error;
    } else if (daysUntil == 0) {
      renewalText = 'Renews today';
      urgencyColor = context.appColors.error;
    } else if (daysUntil <= 2) {
      renewalText = 'Renews in $daysUntil days';
      urgencyColor = context.appColors.error;
    } else if (daysUntil <= 7) {
      renewalText = 'Renews in $daysUntil days';
      urgencyColor = Colors.amber.shade700;
    } else {
      renewalText = 'Renews in $daysUntil days';
    }

    // Calculate annual cost based on billing cycle
    double annualCost = subscription.amount;
    if (subscription.billingCycle == 'monthly') annualCost *= 12;
    if (subscription.billingCycle == 'weekly') annualCost *= 52;
    if (subscription.billingCycle == 'daily') annualCost *= 365;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      color: subscription.isActive ? context.appColors.surfaceContainerLow : context.appColors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: context.appColors.surfaceContainerHighest),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: subscription.isActive ? cat.color.withValues(alpha: 0.15) : context.appColors.surfaceVariant.withValues(alpha: 0.3),
            borderRadius: AppRadius.mdAll,
          ),
          child: Icon(cat.icon, color: subscription.isActive ? cat.color : context.appColors.outline),
        ),
        title: Text(
          subscription.name,
          style: AppTextStyles.bodyLg(color: subscription.isActive ? context.appColors.onSurface : context.appColors.onSurfaceVariant),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${formatCurrency(subscription.amount, currencyCode)} / ${subscription.billingCycle} • ${formatCurrency(annualCost, currencyCode)} / yr',
              style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
            ),
            if (subscription.isActive) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: urgencyColor.withValues(alpha: 0.1),
                  borderRadius: AppRadius.smAll,
                  border: Border.all(color: urgencyColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  renewalText,
                  style: AppTextStyles.labelCaps(color: urgencyColor),
                ),
              ),
            ],
          ],
        ),
        trailing: Switch(
          value: subscription.isActive,
          onChanged: (val) => ref.read(subscriptionsProvider.notifier).toggleActive(subscription),
          activeThumbColor: context.appColors.primaryContainer,
        ),
        onTap: () {
          // Open edit screen
          context.push('${AppRoutes.addSubscription}?id=${subscription.id}', extra: subscription);
        },
      ),
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_repeat_rounded, size: 56, color: context.appColors.outline),
          const SizedBox(height: AppSpacing.md),
          Text('No subscriptions yet', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
          const SizedBox(height: AppSpacing.xs),
          Text('Track your recurring bills here.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
