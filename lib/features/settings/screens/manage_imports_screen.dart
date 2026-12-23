import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/services/excel_import_service.dart';
import '../../../core/services/backup_service.dart';
import '../../../core/utils/backup_crypto.dart';
import '../../expenses/models/expense.dart';
import '../../expenses/providers/expense_provider.dart';
import '../models/import_job.dart';
import '../providers/import_job_provider.dart';
import '../../../core/widgets/shimmer_box.dart';

class ManageImportsScreen extends ConsumerStatefulWidget {
  const ManageImportsScreen({super.key});

  @override
  ConsumerState<ManageImportsScreen> createState() => _ManageImportsScreenState();
}

class _ManageImportsScreenState extends ConsumerState<ManageImportsScreen> {
  bool _isImporting = false;
  bool _isBackingUp = false;
  bool _isRestoring = false;
  double _progress = 0.0;
  String _statusMessage = '';

  Future<({bool confirmed, String? passphrase})> _promptExportOptionsDialog() async {
    bool encrypt = true;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final result = await showDialog<({bool confirmed, String? passphrase})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: ctx.appColors.surfaceContainerHigh,
          title: const Text('Export Full Backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Encrypt with Passphrase'),
                  subtitle: Text(
                    encrypt
                        ? 'Protects financial data with HMAC-verified encryption.'
                        : 'Exports readable plain JSON.',
                    style: AppTextStyles.bodyXs(
                      color: ctx.appColors.onSurfaceVariant,
                    ),
                  ),
                  value: encrypt,
                  onChanged: (v) {
                    setDialogState(() {
                      encrypt = v;
                      errorText = null;
                    });
                  },
                ),
                if (encrypt) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Backup Passphrase',
                      hintText: 'At least 6 characters',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Confirm Passphrase',
                      errorText: errorText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, (confirmed: false, passphrase: null)),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!encrypt) {
                  Navigator.pop(ctx, (confirmed: true, passphrase: null));
                  return;
                }
                final p1 = passCtrl.text;
                final p2 = confirmCtrl.text;
                if (p1.length < 6) {
                  setDialogState(() => errorText = 'Use at least 6 characters.');
                  return;
                }
                if (p1 != p2) {
                  setDialogState(() => errorText = 'Passphrases do not match.');
                  return;
                }
                Navigator.pop(ctx, (confirmed: true, passphrase: p1));
              },
              child: Text(encrypt ? 'Export Encrypted' : 'Export Plain JSON'),
            ),
          ],
        ),
      ),
    );
    return result ?? (confirmed: false, passphrase: null);
  }

  Future<String?> _promptDecryptPassphraseDialog({String? errorMessage}) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.appColors.surfaceContainerHigh,
        title: const Text('Encrypted Backup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter the passphrase used when this backup was exported.',
              style: AppTextStyles.bodySm(color: ctx.appColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Passphrase',
                errorText: errorMessage,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
    AppHaptics.mediumImpact();
    final choice = await _promptExportOptionsDialog();
    if (!choice.confirmed || !mounted) return;

    setState(() => _isBackingUp = true);
    try {
      final result = await ref
          .read(backupServiceProvider)
          .exportFullBackup(passphrase: choice.passphrase);
      if (mounted) {
        final isEnc =
            choice.passphrase != null && choice.passphrase!.isNotEmpty;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Exported ${isEnc ? 'encrypted backup with ' : ''}${result.counts.totalRecords} records across expenses, categories, tags, ledger & budgets!',
            ),
            backgroundColor: context.appColors.primaryContainer,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Backup failed: $e'),
            backgroundColor: context.appColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  Future<void> _restoreBackup() async {
    AppHaptics.selectionClick();
    try {
      final backupService = ref.read(backupServiceProvider);
      final raw = await backupService.pickBackupFileRaw();
      if (raw == null) return;

      BackupPackage package;
      if (isEncryptedBackupEnvelope(raw)) {
        String? errorMsg;
        while (true) {
          if (!mounted) return;
          final passphrase =
              await _promptDecryptPassphraseDialog(errorMessage: errorMsg);
          if (passphrase == null) return;
          try {
            package = await backupService.parseBackupPackageAsync(
              raw,
              passphrase: passphrase,
            );
            break;
          } on FormatException catch (e) {
            errorMsg = e.message;
          }
        }
      } else {
        package = await backupService.parseBackupPackageAsync(raw);
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => _RestoreBackupDialog(package: package),
      );

      if (confirmed != true) return;

      setState(() {
        _isRestoring = true;
        _progress = 0.0;
        _statusMessage = 'Restoring ${package.counts.totalRecords} records...';
      });

      await ref.read(backupServiceProvider).restoreBackup(
        package,
        onProgress: (progress, status) {
          if (mounted) {
            setState(() {
              _progress = progress;
              _statusMessage = status;
            });
          }
        },
      );

      if (mounted) {
        AppHaptics.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Successfully restored ${package.counts.totalRecords} records into Artha!',
            ),
            backgroundColor: context.appColors.primaryContainer,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Restore failed: $e'),
            backgroundColor: context.appColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRestoring = false;
          _progress = 0.0;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _startImport() async {
    final service = ref.read(excelImportServiceProvider);
    
    try {
      final result = await service.pickAndPreview();
      if (result == null) return; // User canceled picker

      // Show preview dialog
      if (!mounted) return;
      final confirmFiles = await showDialog<List<PlatformFile>>(
        context: context,
        builder: (ctx) => _PreviewDialog(
          fileName: result.fileName,
          totalRows: result.totalRows,
          preview: result.preview,
          files: result.files,
        ),
      );

      if (confirmFiles == null || confirmFiles.isEmpty) return;

      final updatedFileName = confirmFiles.length == 1 ? confirmFiles.first.name : '${confirmFiles.length} CSV Files';

      setState(() {
        _isImporting = true;
        _progress = 0.0;
        _statusMessage = 'Importing ${result.totalRows} rows...';
      });

      await service.runImport(
        fileName: updatedFileName,
        files: confirmFiles,
        isCsv: result.isCsv,
        onProgress: (prog) {
          if (mounted) setState(() => _progress = prog);
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Import completed successfully!'), backgroundColor: context.appColors.primaryContainer),
        );
        ref.invalidate(importJobsProvider);
        ref.invalidate(monthlyExpensesProvider);
        ref.invalidate(allExpensesProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: context.appColors.error),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _progress = 0.0;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _undoImport(ImportJob job) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: const Text('Undo Import?'),
        content: Text('This will delete ${job.rowCount} expenses imported from "${job.fileName}". This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => context.pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text('Delete', style: TextStyle(color: context.appColors.error)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(importJobRepositoryProvider).delete(job.id);
      ref.invalidate(importJobsProvider);
      ref.invalidate(monthlyExpensesProvider);
      ref.invalidate(allExpensesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Import deleted.'), backgroundColor: context.appColors.primaryContainer),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: context.appColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(importJobsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Data, Backup & Imports')),
      body: (_isImporting || _isRestoring)
          ? _buildProgress()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                // ── Section 1: Complete JSON Backup & Restore ────────────────
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceContainer,
                    borderRadius: AppRadius.card,
                    border: Border.all(color: context.appColors.primary.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.appColors.primary.withValues(alpha: 0.12),
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Icon(Icons.shield_rounded, color: context.appColors.primary, size: 22),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Complete Data Backup',
                                  style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                                ),
                                Text(
                                  'Disaster Recovery & Portability',
                                  style: AppTextStyles.labelCaps(color: context.appColors.primary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Create a secure offline snapshot of your entire portfolio (expenses, categories, tags, ledger, recurring bills, subscriptions, budgets) or restore data from an existing backup.',
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: _isBackingUp
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.download_rounded, size: 18),
                              label: const Text('Export JSON'),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                backgroundColor: context.appColors.primaryContainer,
                                foregroundColor: context.appColors.onPrimaryContainer,
                              ),
                              onPressed: _isBackingUp ? null : _exportBackup,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.settings_backup_restore_rounded, size: 18),
                              label: const Text('Restore Backup'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              onPressed: _restoreBackup,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // ── Divider with Label ───────────────────────────────────────
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      child: Text(
                        'SPREADSHEET IMPORTS',
                        style: AppTextStyles.labelCaps(color: context.appColors.outline),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                // ── Section 2: CSV Import ────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: context.appColors.tertiaryContainer.withValues(alpha: 0.3),
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: context.appColors.tertiary.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: context.appColors.tertiary, size: 20),
                          const SizedBox(width: AppSpacing.sm),
                          Text('CSV Format Guidelines', style: AppTextStyles.titleMd(color: context.appColors.tertiary)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Please import only CSV files (.csv). Ensure your file contains headers and columns in this order:\n\nDate, Amount, Category',
                        style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Import CSV File'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                    backgroundColor: context.appColors.surfaceContainerHigh,
                    foregroundColor: context.appColors.onSurface,
                  ),
                  onPressed: _startImport,
                ),
                const SizedBox(height: AppSpacing.xl),
                Text('Past Imports', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                const SizedBox(height: AppSpacing.sm),
                jobsAsync.when(
                  loading: () => const Column(
                    children: [
                      ShimmerBox.card(height: 56),
                      SizedBox(height: AppSpacing.sm),
                      ShimmerBox.card(height: 56),
                    ],
                  ),
                  error: (e, _) => Text('Unable to load imports.', style: TextStyle(color: context.appColors.error)),
                  data: (jobs) {
                    if (jobs.isEmpty) {
                      return Text('No previous imports found.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant));
                    }
                    return Column(
                      children: jobs.map((job) => _ImportJobTile(
                        job: job,
                        onUndo: () => _undoImport(job),
                      )).toList(),
                    );
                  },
                ),
              ],
            ),
    );
  }

  Widget _buildProgress() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: AppSpacing.lg),
            Text(_statusMessage, style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
            const SizedBox(height: AppSpacing.md),
            LinearProgressIndicator(value: _progress, backgroundColor: context.appColors.surfaceContainerHigh, color: context.appColors.primary),
            const SizedBox(height: AppSpacing.sm),
            Text('${(_progress * 100).toStringAsFixed(0)}%', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _ImportJobTile extends StatelessWidget {
  final ImportJob job;
  final VoidCallback onUndo;

  const _ImportJobTile({required this.job, required this.onUndo});

  void _showJobDetails(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.appColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.appColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.folder_open_rounded, color: context.appColors.primary, size: 22),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Import Batch Details', style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
                        Text('Imported on ${DateFormat.yMMMd().add_jm().format(job.createdAt)}', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLowest,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Source File:', style: AppTextStyles.labelCaps(color: context.appColors.outline)),
                    Text(job.fileName, style: AppTextStyles.bodyLg(color: context.appColors.onSurface)),
                    const SizedBox(height: AppSpacing.sm),
                    Text('Total Expenses Added:', style: AppTextStyles.labelCaps(color: context.appColors.outline)),
                    Text('${job.rowCount} records', style: AppTextStyles.titleMd(color: context.appColors.primary)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.delete_forever_rounded, size: 18),
                      label: const Text('Delete Import'),
                      style: FilledButton.styleFrom(backgroundColor: context.appColors.error),
                      onPressed: () {
                        Navigator.pop(ctx);
                        onUndo();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.appColors.surfaceContainer,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        onTap: () => _showJobDetails(context),
        title: Text(job.fileName, style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
        subtitle: Text(
          '${job.rowCount} rows • ${DateFormat.yMMMd().format(job.createdAt)}',
          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: context.appColors.error),
              tooltip: 'Delete Import',
              onPressed: onUndo,
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.appColors.outline),
          ],
        ),
      ),
    );
  }
}

class _RestoreBackupDialog extends StatelessWidget {
  final BackupPackage package;

  const _RestoreBackupDialog({required this.package});

  Widget _buildCountChip(BuildContext context, String label, int count, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.appColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: context.appColors.primary),
          const SizedBox(width: 6),
          Text(
            '$count $label',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.appColors.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = package.counts;
    return AlertDialog(
      backgroundColor: context.appColors.surfaceContainerHigh,
      title: Row(
        children: [
          Icon(Icons.settings_backup_restore_rounded, color: context.appColors.primary),
          const SizedBox(width: AppSpacing.sm),
          const Text('Restore Backup'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backup created on ${DateFormat.yMMMd().add_jm().format(package.exportedAt)}',
              style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Package Contents (${counts.totalRecords} total records):',
              style: AppTextStyles.titleMd(color: context.appColors.onSurface),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildCountChip(context, 'Expenses', counts.expenses, Icons.receipt_long_rounded),
                _buildCountChip(context, 'Categories', counts.categories, Icons.category_rounded),
                _buildCountChip(context, 'Tags', counts.tags, Icons.label_rounded),
                _buildCountChip(context, 'Contacts', counts.ledgerPeople, Icons.contacts_rounded),
                _buildCountChip(context, 'Ledger Debts', counts.ledgerEntries, Icons.menu_book_rounded),
                _buildCountChip(context, 'Bills', counts.recurringExpenses, Icons.repeat_rounded),
                _buildCountChip(context, 'Subs', counts.subscriptions, Icons.event_repeat_rounded),
                _buildCountChip(context, 'Budgets', counts.budgets, Icons.account_balance_wallet_rounded),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: context.appColors.primary.withValues(alpha: 0.08),
                borderRadius: AppRadius.smAll,
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: context.appColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'All records will be safely restored and cached offline for instant 0ms access.',
                      style: AppTextStyles.labelCaps(color: context.appColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => context.pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: context.appColors.primaryContainer,
            foregroundColor: context.appColors.onPrimaryContainer,
          ),
          child: const Text('Restore All'),
        ),
      ],
    );
  }
}

class _PreviewDialog extends StatefulWidget {
  final String fileName;
  final int totalRows;
  final List<Expense> preview;
  final List<PlatformFile> files;

  const _PreviewDialog({
    required this.fileName,
    required this.totalRows,
    required this.preview,
    required this.files,
  });

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  late List<PlatformFile> _selectedFiles;

  @override
  void initState() {
    super.initState();
    _selectedFiles = List.from(widget.files);
  }

  void _removeFile(PlatformFile file) {
    setState(() {
      _selectedFiles.remove(file);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.appColors.surfaceContainerHigh,
      title: const Text('Confirm Import'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected Files (${_selectedFiles.length}):',
              style: AppTextStyles.titleMd(color: context.appColors.primary),
            ),
            const SizedBox(height: 8),
            if (_selectedFiles.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 180),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceContainerLowest,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: context.appColors.cardBorder),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  itemCount: _selectedFiles.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, idx) {
                    final f = _selectedFiles[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                      dense: true,
                      leading: Icon(Icons.description_rounded, size: 20, color: context.appColors.primary),
                      title: Text(
                        f.name,
                        style: AppTextStyles.bodySm(color: context.appColors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove this file',
                        icon: Icon(Icons.delete_outline_rounded, color: context.appColors.error, size: 20),
                        onPressed: () => _removeFile(f),
                        visualDensity: VisualDensity.compact,
                      ),
                    );
                  },
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text('All files removed. Please cancel and pick files again.', style: AppTextStyles.bodySm(color: context.appColors.error)),
              ),
            const SizedBox(height: AppSpacing.md),
            Text('Found ${widget.totalRows} valid rows in total.', style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.md),
            if (_selectedFiles.isNotEmpty) ...[
              Text('Preview (First 5):', style: AppTextStyles.titleMd(color: context.appColors.primary)),
              const SizedBox(height: 8),
              ...widget.preview.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: Text(
                  '${DateFormat('dd/MM/yy').format(e.date)} - \$${e.amount} - ${e.categoryId}',
                  style: AppTextStyles.dataMono(color: context.appColors.onSurfaceVariant).copyWith(fontSize: 12),
                ),
              )),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => context.pop<List<PlatformFile>>(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _selectedFiles.isEmpty ? null : () => context.pop(_selectedFiles),
          style: ElevatedButton.styleFrom(backgroundColor: context.appColors.primaryContainer, foregroundColor: context.appColors.onPrimaryContainer),
          child: const Text('Start Import'),
        ),
      ],
    );
  }
}
