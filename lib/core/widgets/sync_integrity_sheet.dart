import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../services/app_haptics.dart';
import '../services/offline_cache_service.dart';
import '../services/offline_sync_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';

/// Shows an interactive bottom sheet detailing local storage integrity,
/// Supabase sync state, queued offline mutations, failed sync dead-letter items,
/// and a manual "Sync Now" trigger.
class SyncIntegritySheet extends ConsumerStatefulWidget {
  const SyncIntegritySheet({super.key});

  static Future<void> show(BuildContext context) {
    AppHaptics.selectionClick();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const SyncIntegritySheet(),
    );
  }

  @override
  ConsumerState<SyncIntegritySheet> createState() => _SyncIntegritySheetState();
}

class _SyncIntegritySheetState extends ConsumerState<SyncIntegritySheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _spinCtrl;
  bool _isManualSyncing = false;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerManualSync() async {
    setState(() => _isManualSyncing = true);
    if (!AppMotion.reduced(context)) {
      _spinCtrl.repeat();
    }
    AppHaptics.mediumImpact();

    try {
      final processed = await ref
          .read(offlineSyncServiceProvider.notifier)
          .syncPendingMutations();
      if (mounted) {
        AppHaptics.success();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              processed > 0
                  ? 'Successfully synchronized $processed changes.'
                  : 'Sync check completed.',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        AppHaptics.warning();
      }
    } finally {
      if (mounted) {
        _spinCtrl.stop();
        _spinCtrl.reset();
        setState(() => _isManualSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final syncState = ref.watch(offlineSyncServiceProvider);
    final notifier = ref.read(offlineSyncServiceProvider.notifier);
    final failedMutations = notifier.getFailedMutations();
    final hasPending = syncState.pendingCount > 0;
    final hasFailed = syncState.failedCount > 0;
    final isSyncing = syncState.isSyncing || _isManualSyncing;

    final reduced = AppMotion.reduced(context);
    if (isSyncing && !reduced && !_spinCtrl.isAnimating) {
      _spinCtrl.repeat();
    } else if ((!isSyncing || reduced) && _spinCtrl.isAnimating) {
      _spinCtrl.stop();
      _spinCtrl.reset();
    }

    final lastSyncText = syncState.lastSyncedAt != null
        ? DateFormat('MMM d, h:mm a').format(syncState.lastSyncedAt!)
        : 'Not synced yet';

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.outlineVariant.withValues(alpha: 0.4),
                    borderRadius: AppRadius.pill,
                  ),
                ),
              ),

              // Header Row
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasFailed
                          ? colors.error.withValues(alpha: 0.15)
                          : hasPending
                              ? colors.warning.withValues(alpha: 0.15)
                              : colors.primaryContainer.withValues(alpha: 0.15),
                    ),
                    child: Icon(
                      hasFailed
                          ? Icons.sync_problem_rounded
                          : hasPending
                              ? Icons.cloud_queue_rounded
                              : Icons.cloud_done_rounded,
                      color: hasFailed
                          ? colors.error
                          : hasPending
                              ? colors.warning
                              : colors.primaryContainer,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cloud & Data Integrity',
                          style: AppTextStyles.titleMd(color: colors.onSurface),
                        ),
                        Text(
                          hasFailed
                              ? '${syncState.failedCount} failed sync ${syncState.failedCount == 1 ? 'item' : 'items'} in recovery vault'
                              : hasPending
                                  ? '${syncState.pendingCount} offline mutations queued'
                                  : 'Last synced: $lastSyncText',
                          style: AppTextStyles.bodySm(
                              color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),

              // Status Details Card
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadius.mdValue),
                  border: Border.all(color: colors.cardBorder),
                ),
                child: Column(
                  children: [
                    _StatusRow(
                      icon: Icons.lock_outline_rounded,
                      title: 'Local Vault',
                      subtitle: 'On-Device Cache & Mutation Journal',
                      statusWidget: Icon(Icons.check_circle_rounded,
                          size: 18, color: colors.primaryContainer),
                    ),
                    Divider(color: colors.cardBorder, height: AppSpacing.lg),
                    _StatusRow(
                      icon: Icons.schedule_rounded,
                      title: 'Last Cloud Sync',
                      subtitle: lastSyncText,
                      statusWidget: Text(
                        syncState.lastSyncedAt != null ? 'Recorded' : 'Pending',
                        style: AppTextStyles.labelCaps(
                            color: colors.primaryContainer),
                      ),
                    ),
                    Divider(color: colors.cardBorder, height: AppSpacing.lg),
                    _StatusRow(
                      icon: Icons.sync_rounded,
                      title: 'Offline Queue',
                      subtitle: hasPending
                          ? '${syncState.pendingCount} mutations waiting for network'
                          : 'Queue empty • Zero pending writes',
                      statusWidget: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: hasPending
                              ? colors.warning.withValues(alpha: 0.15)
                              : colors.primaryContainer.withValues(alpha: 0.15),
                          borderRadius: AppRadius.pill,
                        ),
                        child: Text(
                          hasPending ? '${syncState.pendingCount}' : 'Synced',
                          style: AppTextStyles.labelCaps(
                            color: hasPending
                                ? colors.warning
                                : colors.primaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Dead-Letter Recovery Vault
              if (failedMutations.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'FAILED SYNC VAULT (${failedMutations.length})',
                      style: AppTextStyles.labelCaps(color: colors.error)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    TextButton(
                      onPressed: isSyncing
                          ? null
                          : () async {
                              AppHaptics.mediumImpact();
                              await notifier.retryAllFailedMutations();
                            },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Retry All'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final f in failedMutations)
                  _FailedMutationTile(
                    failed: f,
                    onRetry: () async {
                      AppHaptics.selectionClick();
                      await notifier.retryFailedMutation(f.mutation.id);
                    },
                    onCopyJson: () async {
                      AppHaptics.lightImpact();
                      await Clipboard.setData(
                        ClipboardData(
                          text: const JsonEncoder.withIndent('  ')
                              .convert(f.toMap()),
                        ),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copied recovery JSON to clipboard.'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    onDiscard: () async {
                      AppHaptics.warning();
                      await notifier.discardFailedMutation(f.mutation.id);
                    },
                  ),
              ],

              const SizedBox(height: AppSpacing.lg),

              // Manual Sync Action Button
              FilledButton.icon(
                onPressed: isSyncing ? null : _triggerManualSync,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
                ),
                icon: RotationTransition(
                  turns: _spinCtrl,
                  child: const Icon(Icons.sync_rounded, size: 20),
                ),
                label: Text(
                  isSyncing ? 'Synchronizing...' : 'Sync Now',
                  style: AppTextStyles.labelLg(color: colors.onPrimaryContainer),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }
}

class _FailedMutationTile extends StatelessWidget {
  final FailedMutation failed;
  final VoidCallback onRetry;
  final VoidCallback onCopyJson;
  final VoidCallback onDiscard;

  const _FailedMutationTile({
    required this.failed,
    required this.onRetry,
    required this.onCopyJson,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final label = failed.mutation.action.name;
    final dateStr = DateFormat('MMM d, HH:mm').format(failed.failedAt);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: colors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.mdValue),
        border: Border.all(color: colors.error.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 16, color: colors.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.bodySm(color: colors.onSurface)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                dateStr,
                style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            failed.errorMessage,
            style: AppTextStyles.bodyXs(color: colors.error),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onCopyJson,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Copy JSON'),
              ),
              TextButton(
                onPressed: onDiscard,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: colors.error,
                ),
                child: const Text('Discard'),
              ),
              const SizedBox(width: 4),
              FilledButton.tonal(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget statusWidget;

  const _StatusRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusWidget,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        Icon(icon, size: 20, color: colors.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.bodyMd(color: colors.onSurface)),
              Text(subtitle,
                  style: AppTextStyles.bodyXs(color: colors.onSurfaceVariant)),
            ],
          ),
        ),
        statusWidget,
      ],
    );
  }
}
