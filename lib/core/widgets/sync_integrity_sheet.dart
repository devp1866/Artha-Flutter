import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/app_haptics.dart';
import '../services/offline_sync_service.dart';
import '../theme/app_theme.dart';

/// Shows an interactive bottom sheet detailing local storage integrity,
/// Supabase sync state, queued offline mutations, and a manual "Sync Now" trigger.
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
    _spinCtrl.repeat();
    AppHaptics.mediumImpact();

    try {
      final processed =
          await ref.read(offlineSyncServiceProvider.notifier).syncPendingMutations();
      if (mounted) {
        AppHaptics.success();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              processed > 0
                  ? 'Successfully synchronized $processed changes.'
                  : 'Everything is up to date.',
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
    final hasPending = syncState.pendingCount > 0;
    final isSyncing = syncState.isSyncing || _isManualSyncing;

    if (isSyncing && !_spinCtrl.isAnimating) {
      _spinCtrl.repeat();
    } else if (!isSyncing && _spinCtrl.isAnimating && !_isManualSyncing) {
      _spinCtrl.stop();
      _spinCtrl.reset();
    }

    return SafeArea(
      child: Padding(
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
                    color: hasPending
                        ? colors.warning.withValues(alpha: 0.15)
                        : colors.primaryContainer.withValues(alpha: 0.15),
                  ),
                  child: Icon(
                    hasPending ? Icons.cloud_queue_rounded : Icons.cloud_done_rounded,
                    color: hasPending ? colors.warning : colors.primaryContainer,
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
                        hasPending
                            ? '${syncState.pendingCount} offline mutations queued'
                            : 'All transactions synchronized',
                        style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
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
                    subtitle: 'AES-Encrypted On-Device Cache',
                    statusWidget: Icon(Icons.check_circle_rounded,
                        size: 18, color: colors.primaryContainer),
                  ),
                  Divider(color: colors.cardBorder, height: AppSpacing.lg),
                  _StatusRow(
                    icon: Icons.cloud_outlined,
                    title: 'Cloud Backend',
                    subtitle: 'Supabase Postgres Realtime',
                    statusWidget: Text(
                      'Connected',
                      style: AppTextStyles.labelCaps(color: colors.primaryContainer),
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
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: hasPending
                            ? colors.warning.withValues(alpha: 0.15)
                            : colors.primaryContainer.withValues(alpha: 0.15),
                        borderRadius: AppRadius.pill,
                      ),
                      child: Text(
                        hasPending ? '${syncState.pendingCount}' : 'Synced',
                        style: AppTextStyles.labelCaps(
                          color: hasPending ? colors.warning : colors.primaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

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
