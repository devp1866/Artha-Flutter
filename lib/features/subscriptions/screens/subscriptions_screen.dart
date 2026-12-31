import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/motion/animated_money_text.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../categories/providers/category_provider.dart';
import '../models/subscription.dart';
import '../providers/subscription_provider.dart';

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subsAsync = ref.watch(subscriptionsProvider);
    final currencyCode = ref.watch(currencyProvider);
    final priceChanges = ref.watch(subscriptionPriceChangesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Subscriptions'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          AppHaptics.mediumImpact();
          context.push(AppRoutes.addSubscription);
        },
        shape: const CircleBorder(),
        tooltip: 'Add Subscription',
        backgroundColor: context.appColors.primaryContainer,
        child: Icon(
          Icons.add_rounded,
          color: context.appColors.onPrimaryContainer,
        ),
      ),
      body: SmoothStateSwitcher(
        alignment: Alignment.topCenter,
        child: subsAsync.when(
          loading: () => const ListShimmer(key: ValueKey('subs_loading')),
          error: (e, _) => AppErrorView(
            key: const ValueKey('subs_error'),
            message: 'Unable to load subscriptions.',
            onRetry: () => ref.invalidate(subscriptionsProvider),
          ),
          data: (subs) {
            if (subs.isEmpty) {
              return EmptyStateWidget(
                key: const ValueKey('subs_empty'),
                icon: Icons.event_repeat_rounded,
                title: 'No subscriptions yet',
                subtitle: 'Track your recurring bills.',
                ctaLabel: 'Add Subscription',
                onCta: () => context.push(AppRoutes.addSubscription),
              );
            }

            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final activeSubs = subs.where((s) => s.isActive).toList();
            final inactiveSubs = subs.where((s) => !s.isActive).toList();

            final totalMonthlyCost =
                Money.sum(activeSubs.map((s) => s.monthlyCost));

            final upcomingWeek = activeSubs.where((s) {
              final renewal = DateTime(
                s.nextRenewalDate.year,
                s.nextRenewalDate.month,
                s.nextRenewalDate.day,
              );
              final diff = renewal.difference(today).inDays;
              return diff >= 0 && diff <= 7;
            }).toList()
              ..sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));

            final upcomingTotal =
                Money.sum(upcomingWeek.map((s) => s.amount));

            return ListView(
              key: const ValueKey('subs_data'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              96,
            ),
            children: [
              // Summary Card
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLow,
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(
                    color: context.appColors.surfaceContainerHighest,
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      'Total monthly cost',
                      style: AppTextStyles.labelCaps(
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    AnimatedMoneyText(
                      amount: totalMonthlyCost,
                      currencyCode: currencyCode,
                      style: AppTextStyles.dataMonoHero(
                        color: context.appColors.primary,
                      ).copyWith(fontSize: 32),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatCurrency(totalMonthlyCost.multiplyByInt(12), currencyCode)} / year across ${activeSubs.length} active',
                      style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (upcomingWeek.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _UpcomingWeekCard(
                  upcoming: upcomingWeek,
                  totalDue: upcomingTotal,
                  currencyCode: currencyCode,
                  today: today,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),

              if (activeSubs.isNotEmpty) ...[
                Text(
                  'Active Subscriptions',
                  style: AppTextStyles.titleMd(
                    color: context.appColors.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ...activeSubs.map(
                  (s) => _SubscriptionCard(
                    subscription: s,
                    ref: ref,
                    currencyCode: currencyCode,
                    priceChange: priceChanges[s.id],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              if (inactiveSubs.isNotEmpty) ...[
                Text(
                  'Inactive',
                  style: AppTextStyles.titleMd(
                    color: context.appColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ...inactiveSubs.map(
                  (s) => _SubscriptionCard(
                    subscription: s,
                    ref: ref,
                    currencyCode: currencyCode,
                    priceChange: priceChanges[s.id],
                  ),
                ),
              ],
            ],
          );
        },
      ),
      ),
    );
  }
}

class _UpcomingWeekCard extends StatelessWidget {
  final List<Subscription> upcoming;
  final Money totalDue;
  final String currencyCode;
  final DateTime today;

  const _UpcomingWeekCard({
    required this.upcoming,
    required this.totalDue,
    required this.currencyCode,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.primary.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Next 7 Days',
                  style: AppTextStyles.titleMd(color: colors.onSurface),
                ),
              ),
              Text(
                '${formatCurrency(totalDue, currencyCode)} due',
                style: AppTextStyles.labelCaps(color: colors.primary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...upcoming.map((s) {
            final renewal = DateTime(
              s.nextRenewalDate.year,
              s.nextRenewalDate.month,
              s.nextRenewalDate.day,
            );
            final days = renewal.difference(today).inDays;
            final badge = switch (days) {
              0 => 'Today',
              1 => 'Tomorrow',
              _ => 'In $days d',
            };
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: InkWell(
                borderRadius: AppRadius.smAll,
                onTap: () => context.push(
                  '${AppRoutes.addSubscription}?id=${s.id}',
                  extra: s,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.name,
                        style: AppTextStyles.bodyMd(color: colors.onSurface),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: days <= 1
                            ? colors.error.withValues(alpha: 0.14)
                            : colors.surfaceContainerHigh,
                        borderRadius: AppRadius.smAll,
                      ),
                      child: Text(
                        badge,
                        style: AppTextStyles.labelCaps(
                          color: days <= 1 ? colors.error : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCurrency(s.amount, currencyCode),
                      style: AppTextStyles.bodyMd(color: colors.onSurface)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final Subscription subscription;
  final WidgetRef ref;
  final String currencyCode;
  final SubscriptionPriceChange? priceChange;

  const _SubscriptionCard({
    required this.subscription,
    required this.ref,
    required this.currencyCode,
    this.priceChange,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cat =
        ref.watch(categoryProvider.notifier).byId(subscription.categoryId);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final renewalDay = DateTime(
      subscription.nextRenewalDate.year,
      subscription.nextRenewalDate.month,
      subscription.nextRenewalDate.day,
    );
    final daysUntil = renewalDay.difference(today).inDays;

    final String renewalText;
    Color urgencyColor = colors.onSurfaceVariant;

    if (daysUntil < 0) {
      renewalText = 'Overdue';
      urgencyColor = colors.error;
    } else if (daysUntil == 0) {
      renewalText = 'Renews today';
      urgencyColor = colors.error;
    } else if (daysUntil <= 2) {
      renewalText = 'Renews in $daysUntil days';
      urgencyColor = colors.error;
    } else if (daysUntil <= 7) {
      renewalText = 'Renews in $daysUntil days';
      urgencyColor = Colors.amber.shade700;
    } else {
      renewalText = 'Renews in $daysUntil days';
    }

    Money annualCost = subscription.amount;
    if (subscription.billingCycle == 'monthly') annualCost = annualCost.multiplyByInt(12);
    if (subscription.billingCycle == 'weekly') annualCost = annualCost.multiplyByInt(52);
    if (subscription.billingCycle == 'daily') annualCost = annualCost.multiplyByInt(365);

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      color: subscription.isActive
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: colors.surfaceContainerHighest),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: subscription.isActive
                ? cat.color.withValues(alpha: 0.15)
                : colors.surfaceVariant.withValues(alpha: 0.3),
            borderRadius: AppRadius.mdAll,
          ),
          child: Icon(
            cat.icon,
            color: subscription.isActive ? cat.color : colors.outline,
          ),
        ),
        title: Text(
          subscription.name,
          style: AppTextStyles.bodyLg(
            color: subscription.isActive
                ? colors.onSurface
                : colors.onSurfaceVariant,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${formatCurrency(subscription.amount, currencyCode)} / ${subscription.billingCycle} • ${formatCurrency(annualCost, currencyCode)} / yr',
              style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
            ),
            if (subscription.isActive || priceChange != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (subscription.isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: urgencyColor.withValues(alpha: 0.1),
                        borderRadius: AppRadius.smAll,
                        border: Border.all(
                          color: urgencyColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        renewalText,
                        style: AppTextStyles.labelCaps(color: urgencyColor),
                      ),
                    ),
                  if (priceChange != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (priceChange!.isIncrease
                                ? Colors.amber.shade700
                                : colors.primary)
                            .withValues(alpha: 0.12),
                        borderRadius: AppRadius.smAll,
                        border: Border.all(
                          color: (priceChange!.isIncrease
                                  ? Colors.amber.shade700
                                  : colors.primary)
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        '${priceChange!.isIncrease ? '↑' : '↓'} ${priceChange!.percentChange.abs().toStringAsFixed(0)}% vs ${formatCurrency(priceChange!.previousAmount, currencyCode)}',
                        style: AppTextStyles.labelCaps(
                          color: priceChange!.isIncrease
                              ? Colors.amber.shade700
                              : colors.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
        trailing: Switch(
          value: subscription.isActive,
          onChanged: (val) {
            AppHaptics.selectionClick();
            ref.read(subscriptionsProvider.notifier).toggleActive(subscription);
          },
          activeThumbColor: colors.primaryContainer,
        ),
        onTap: () {
          AppHaptics.lightImpact();
          context.push(
            '${AppRoutes.addSubscription}?id=${subscription.id}',
            extra: subscription,
          );
        },
      ),
    );
  }
}
