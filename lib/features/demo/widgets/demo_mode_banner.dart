import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../demo_mode_service.dart';

/// Persistent visible banner shown across all screens while in Demo Mode.
/// Tapping Exit wipes `artha_demo.db` and returns to the login screen.
class DemoModeBanner extends ConsumerWidget {
  const DemoModeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDemo = ref.watch(demoModeActiveProvider);
    if (!isDemo) return const SizedBox.shrink();

    final colors = context.appColors;
    return Material(
      color: colors.primaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Row(
            children: [
              Icon(
                Icons.science_outlined,
                size: 16,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Semantics(
                  label: 'Demo mode active. Sample data only, not synced.',
                  child: Text(
                    'Demo Mode • Sample data stays on device',
                    style: AppTextStyles.bodyXs(
                      color: colors.onPrimaryContainer,
                    ).copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final demoDb = ref.read(demoLocalDbProvider);
                  ref.read(demoLocalDbProvider.notifier).state = null;
                  ref.read(demoModeActiveProvider.notifier).state = false;
                  await DemoModeManager.wipeAndClose(demoDb);
                  if (context.mounted) {
                    context.go(AppRoutes.login);
                  }
                },
                style: TextButton.styleFrom(
                  foregroundColor: colors.onPrimaryContainer,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('Exit Demo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
