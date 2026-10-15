import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/app_haptics.dart';
import '../services/offline_sync_service.dart';
import '../theme/app_theme.dart';

/// A sleek, non-intrusive status pill that appears only when offline mutations
/// are queued or currently replaying against Supabase.
class OfflineSyncBadge extends ConsumerStatefulWidget {
  const OfflineSyncBadge({super.key});

  @override
  ConsumerState<OfflineSyncBadge> createState() => _OfflineSyncBadgeState();
}

class _OfflineSyncBadgeState extends ConsumerState<OfflineSyncBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(offlineSyncServiceProvider);

    if (syncState.isSyncing) {
      if (!_spinCtrl.isAnimating) {
        _spinCtrl.repeat();
      }
    } else {
      if (_spinCtrl.isAnimating) {
        _spinCtrl.stop();
        _spinCtrl.reset();
      }
    }

    if (syncState.pendingCount == 0 && !syncState.isSyncing) {
      return const SizedBox.shrink();
    }

    final isSyncing = syncState.isSyncing;
    final count = syncState.pendingCount;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: isSyncing
              ? null
              : () async {
                  AppHaptics.lightImpact();
                  final synced = await ref
                      .read(offlineSyncServiceProvider.notifier)
                      .syncPendingMutations();
                  if (context.mounted && synced > 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Synced $synced pending ${synced == 1 ? 'item' : 'items'} successfully.',
                        ),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isSyncing
                  ? context.appColors.primaryContainer.withValues(alpha: 0.70)
                  : context.appColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSyncing
                    ? context.appColors.primary.withValues(alpha: 0.3)
                    : context.appColors.outline.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSyncing)
                  RotationTransition(
                    turns: _spinCtrl,
                    child: Icon(
                      Icons.sync_rounded,
                      size: 15,
                      color: context.appColors.onPrimaryContainer,
                    ),
                  )
                else
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 15,
                    color: context.appColors.primary,
                  ),
                const SizedBox(width: 7),
                Text(
                  isSyncing
                      ? 'Syncing changes...'
                      : '$count offline ${count == 1 ? 'change' : 'changes'} queued • Tap to sync',
                  style: AppTextStyles.bodySm(
                    color: isSyncing
                        ? context.appColors.onPrimaryContainer
                        : context.appColors.onSurface,
                  ).copyWith(fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
