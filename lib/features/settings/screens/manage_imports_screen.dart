import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/services/excel_import_service.dart';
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
  double _progress = 0.0;
  String _statusMessage = '';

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
      appBar: AppBar(title: const Text('Manage Imports')),
      body: _isImporting
          ? _buildProgress()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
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
                          Text('Important', style: AppTextStyles.titleMd(color: context.appColors.tertiary)),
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
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton.icon(
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Import CSV File'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                    backgroundColor: context.appColors.primaryContainer,
                    foregroundColor: context.appColors.onPrimaryContainer,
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

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.appColors.surfaceContainer,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        title: Text(job.fileName, style: AppTextStyles.titleMd(color: context.appColors.onSurface)),
        subtitle: Text(
          '${job.rowCount} rows • ${DateFormat.yMMMd().format(job.createdAt)}',
          style: AppTextStyles.bodySm(color: context.appColors.onSurfaceVariant),
        ),
        trailing: IconButton(
          icon: Icon(Icons.undo_rounded, color: context.appColors.error),
          tooltip: 'Delete Import',
          onPressed: onUndo,
        ),
      ),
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
            if (_selectedFiles.length > 1) ...[
              Text('Selected Files:', style: AppTextStyles.titleMd(color: context.appColors.primary)),
              const SizedBox(height: 8),
              ..._selectedFiles.map((f) => ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(f.name, style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
                trailing: IconButton(
                  tooltip: 'Remove file',
                  icon: Icon(Icons.close_rounded, color: context.appColors.error),
                  onPressed: () => _removeFile(f),
                  visualDensity: VisualDensity.compact,
                ),
              )),
              const SizedBox(height: AppSpacing.md),
            ] else ...[
              Text('File: ${_selectedFiles.isNotEmpty ? _selectedFiles.first.name : "None"}', style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
              Text('Found ${widget.totalRows} valid rows.', style: AppTextStyles.bodySm(color: context.appColors.onSurface)),
              const SizedBox(height: AppSpacing.md),
            ],
            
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
            ] else
              Text('No files selected.', style: AppTextStyles.bodySm(color: context.appColors.error)),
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
