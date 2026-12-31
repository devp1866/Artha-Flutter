import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/offline_sync_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'sync_integrity_sheet.dart';

/// A sleek, non-intrusive status pill that appears when offline mutations
/// are queued, replaying, or require review in the sync dead-letter vault.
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
    final reduced = AppMotion.reduced(context);

    if (syncState.isSyncing && !reduced) {
      if (!_spinCtrl.isAnimating) {
        _spinCtrl.repeat();
      }
    } else {
      if (_spinCtrl.isAnimating) {
        _spinCtrl.stop();
        _spinCtrl.reset();
      }
    }

    final isSyncing = syncState.isSyncing;
    final count = syncState.pendingCount;
    final failedCount = syncState.failedCount;
    final isVisible = count > 0 || failedCount > 0 || isSyncing;

    final hasError = failedCount > 0 && !isSyncing;
    final statusText = isSyncing
        ? 'Syncing changes...'
        : hasError
            ? '$failedCount sync ${failedCount == 1 ? 'issue' : 'issues'} need review • Tap to inspect'
            : '$count offline ${count == 1 ? 'change' : 'changes'} queued • Tap to sync';

    final animDuration = AppMotion.of(context, AppMotion.fast);

    return AnimatedSize(
      duration: animDuration,
      curve: AppMotion.curveOf(context, AppMotion.standard),
      child: AnimatedSwitcher(
        duration: animDuration,
        switchInCurve: AppMotion.curveOf(context, AppMotion.standard),
        switchOutCurve: AppMotion.curveOf(context, AppMotion.exit),
        child: !isVisible
            ? const SizedBox.shrink(key: ValueKey('sync_hidden'))
            : Padding(
                key: ValueKey(
                  isSyncing ? 'syncing' : (hasError ? 'sync_err' : 'sync_q'),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      SyncIntegritySheet.show(context);
                    },
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.medium),
                      curve: AppMotion.curveOf(context, AppMotion.standard),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSyncing
                            ? context.appColors.primaryContainer
                                .withValues(alpha: 0.70)
                            : hasError
                                ? context.appColors.error
                                    .withValues(alpha: 0.14)
                                : context.appColors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSyncing
                              ? context.appColors.primary.withValues(alpha: 0.3)
                              : hasError
                                  ? context.appColors.error
                                      .withValues(alpha: 0.45)
                                  : context.appColors.outline
                                      .withValues(alpha: 0.2),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSyncing && !reduced)
                            RotationTransition(
                              turns: _spinCtrl,
                              child: Icon(
                                Icons.sync_rounded,
                                size: 15,
                                color: context.appColors.onPrimaryContainer,
                              ),
                            )
                          else if (isSyncing)
                            Icon(
                              Icons.sync_rounded,
                              size: 15,
                              color: context.appColors.onPrimaryContainer,
                            )
                          else
                            Icon(
                              hasError
                                  ? Icons.sync_problem_rounded
                                  : Icons.cloud_off_rounded,
                              size: 15,
                              color: hasError
                                  ? context.appColors.error
                                  : context.appColors.primary,
                            ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              statusText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySm(
                                color: isSyncing
                                    ? context.appColors.onPrimaryContainer
                                    : hasError
                                        ? context.appColors.error
                                        : context.appColors.onSurface,
                              ).copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
