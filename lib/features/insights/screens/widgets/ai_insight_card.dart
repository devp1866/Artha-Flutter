import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../../core/widgets/shimmer_box.dart';
import '../../../../core/supabase/supabase_provider.dart';
import '../../../../core/services/entitlement_service.dart';
import '../../providers/gemini_service.dart';

class AiInsightCard extends ConsumerWidget {
  final DateTime month;
  const AiInsightCard({super.key, required this.month});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOptedIn = ref.watch(aiInsightsOptInProvider);

    if (!isOptedIn) {
      return Container(
        decoration: BoxDecoration(
          color: context.appColors.primaryContainer.withValues(alpha: 0.1),
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: context.appColors.primary.withValues(alpha: 0.3)),
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: context.appColors.primary, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Text('Actionable Insights',
                    style: AppTextStyles.labelCaps(color: context.appColors.primary)),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerHigh,
                borderRadius: AppRadius.mdAll,
                border: Border.all(color: context.appColors.primary.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: context.appColors.primary),
                      const SizedBox(width: AppSpacing.xs),
                      Text('Privacy-First AI Insights',
                          style: AppTextStyles.bodySm(color: context.appColors.primary)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'AI Insights are disabled. Enable to receive personalized financial tips based on your category aggregates. Personal notes and contacts are never transmitted.',
                    style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        final user = ref.read(supabaseClientProvider).auth.currentUser;
                        await ref.read(geminiServiceProvider).setOptIn(true, userId: user?.id);
                        ref.read(aiInsightsOptInProvider.notifier).state = true;
                        ref.invalidate(geminiTipProvider(month));
                      },
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Enable AI Insights'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final tipAsync = ref.watch(geminiTipProvider(month));

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.primaryContainer.withValues(alpha: 0.1),
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.primary.withValues(alpha: 0.3)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: context.appColors.primary, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Actionable Insights',
                      style: AppTextStyles.labelCaps(color: context.appColors.primary)),
                ],
              ),
              IconButton(
                icon: Icon(Icons.refresh, color: context.appColors.primary, size: 20),
                tooltip: 'Refresh AI Insights',
                onPressed: () async {
                  final hasAccess =
                      ref.read(entitlementServiceProvider).hasAccess(FeatureKey.geminiInsights);
                  if (hasAccess) {
                    final user = ref.read(supabaseClientProvider).auth.currentUser;
                    if (user != null) {
                      final prefs = await SharedPreferences.getInstance();
                      final lastFetchStr = prefs.getString('gemini_last_fetch_${user.id}');
                      bool rateLimited = false;
                      if (lastFetchStr != null) {
                        final lastFetch = DateTime.tryParse(lastFetchStr);
                        final now = DateTime.now();
                        if (lastFetch != null &&
                            lastFetch.year == now.year &&
                            lastFetch.month == now.month &&
                            lastFetch.day == now.day) {
                          if ((lastFetch.hour < 12) == (now.hour < 12)) {
                            rateLimited = true;
                          }
                        }
                      }

                      if (rateLimited) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'AI Insights update automatically twice a day (morning & evening).')),
                          );
                        }
                      } else {
                        await ref.read(geminiServiceProvider).clearCache(user.id, month);
                        ref.invalidate(geminiTipProvider(month));
                      }
                    }
                  }
                },
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SmoothStateSwitcher(
            alignment: Alignment.topCenter,
            child: tipAsync.when(
              loading: () => Column(
                key: const ValueKey('ai_loading'),
                children: List.generate(
                  3,
                  (index) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ShimmerBox.card(height: 60),
                  ),
                ),
              ),
              error: (e, _) => Container(
                key: const ValueKey('ai_error'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerHigh,
                borderRadius: AppRadius.mdAll,
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: context.appColors.onSurfaceVariant),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text("Insights currently unavailable.",
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                  ),
                ],
              ),
            ),
            data: (tips) {
              if (tips.isEmpty) {
                return Container(
                  key: const ValueKey('ai_empty'),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainerHigh,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_outlined, color: context.appColors.onSurfaceVariant),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          "No AI insights available for this month yet.",
                          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                key: const ValueKey('ai_data'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ...tips.map((tip) {
                    final lower = tip.toLowerCase();
                    IconData icon = Icons.lightbulb_outline_rounded;
                    if (lower.contains('budget')) {
                      icon = Icons.account_balance_wallet_outlined;
                    } else if (lower.contains('trend') ||
                        lower.contains('increase') ||
                        lower.contains('decrease')) {
                      icon = Icons.trending_up_rounded;
                    } else if (lower.contains('category')) {
                      icon = Icons.category_outlined;
                    }

                    String headline = 'Insight';
                    String detail = tip;
                    if (tip.contains(':')) {
                      final parts = tip.split(':');
                      headline = parts[0].trim();
                      detail = parts.sublist(1).join(':').trim();
                    } else if (tip.contains('-')) {
                      final parts = tip.split('-');
                      headline = parts[0].trim();
                      detail = parts.sublist(1).join('-').trim();
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: context.appColors.surface,
                        borderRadius: AppRadius.mdAll,
                        border: Border.all(
                            color: context.appColors.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.appColors.primaryContainer.withValues(alpha: 0.3),
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Icon(icon, color: context.appColors.primary, size: 18),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(headline,
                                    style: AppTextStyles.labelCaps(color: context.appColors.onSurface)
                                        .copyWith(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text(detail,
                                    style: AppTextStyles.bodySm(
                                        color: context.appColors.onSurfaceVariant)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      'AI Insights update automatically twice a day.',
                      style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant.withValues(alpha: 0.7)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              );
            },
          ),
          ),
        ],
      ),
    );
  }
}
