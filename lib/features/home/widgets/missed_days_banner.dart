import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/router/app_router.dart';
import '../../history/providers/catch_up_provider.dart';

class MissedDaysBanner extends ConsumerWidget {
  const MissedDaysBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missedDays = ref.watch(missedDaysCountProvider);
    final isDismissed = ref.watch(catchUpDismissedProvider);

    if (missedDays < 2 || isDismissed) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.primaryContainer.withValues(alpha: 0.25),
        borderRadius: AppRadius.card,
        border: Border.all(
          color: context.appColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.appColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_mode_rounded,
                  size: 20,
                  color: context.appColors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Missed $missedDays days of logging?',
                  style: AppTextStyles.titleMd(color: context.appColors.onSurface)
                      .copyWith(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                color: context.appColors.onSurfaceVariant,
                onPressed: () {
                  AppHaptics.lightImpact();
                  ref.read(catchUpDismissedProvider.notifier).state = true;
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(left: 44.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catch up quickly with continuous rapid entry.',
                  style: AppTextStyles.bodySm(
                    color: context.appColors.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Catch Up Now'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                  ),
                  onPressed: () {
                    AppHaptics.lightImpact();
                    context.push(AppRoutes.catchUp);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
