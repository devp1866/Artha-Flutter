import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../features/expenses/models/expense.dart';
import '../../features/expenses/providers/expense_provider.dart';
import '../../features/settings/models/import_job.dart';
import '../../features/settings/providers/import_job_provider.dart';
import '../../features/categories/providers/category_provider.dart';
import '../errors/app_error.dart';
import '../supabase/supabase_provider.dart';
import '../utils/money.dart';

class ExcelImportService {
  final Ref _ref;
  ExcelImportService(this._ref);

  /// Picks an Excel/CSV file (or multiple CSVs) and returns a preview of the first few parsed expenses and the total row count
  Future<({String fileName, int totalRows, List<Expense> preview, List<PlatformFile> files, bool isCsv})?> pickAndPreview() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv'],
      allowMultiple: true,
    );

    if (result == null || result.files.isEmpty) return null;

    final isCsv = result.files.first.extension?.toLowerCase() == 'csv';
    
    if (result.files.length > 1) {
      if (result.files.any((f) => f.extension?.toLowerCase() != 'csv')) {
        throw Exception('When selecting multiple files, all files must be CSVs.');
      }
      if (!isCsv) {
        throw Exception('Multiple Excel files are not supported. Please select multiple CSV files instead.');
      }
    }

    int totalRows = 0;
    final List<Expense> preview = [];
    final files = result.files;
    final fileName = result.files.length == 1 ? result.files.first.name : '${result.files.length} CSV Files';

    if (isCsv) {
      for (final file in result.files) {
        final bytes = file.bytes ?? await File(file.path!).readAsBytes();
        final csvString = utf8.decode(bytes);
      final fields = csv.decode(csvString);
      
      for (int i = 1; i < fields.length; i++) {
        final row = fields[i];
        if (row.length < 3) continue;

        try {
          String? dateStr, amountStr, categoryStr;
          if (row.length >= 4 && _parseDate(row[1]?.toString() ?? '') != null) {
            dateStr = row[1]?.toString();
            amountStr = row[2]?.toString();
            categoryStr = row[3]?.toString();
          } else if (row.length >= 3 && _parseDate(row[0]?.toString() ?? '') != null) {
            dateStr = row[0]?.toString();
            amountStr = row[1]?.toString();
            categoryStr = row[2]?.toString();
          }

          if (dateStr == null || amountStr == null || categoryStr == null) continue;

          final date = _parseDate(dateStr);
          if (date == null) continue;

          final amount = _parseAmount(amountStr);
          if (amount == null) continue;

          totalRows++;
          if (preview.length < 5) {
            preview.add(_createPreviewExpense(date, amount, categoryStr));
          }
        } catch (e, st) {
          reportNonFatal(e, st, 'excel_import.preview.csv_row');
        }
      }
      }
    } else {
      // Excel Parse (Single file)
      final bytes = result.files.first.bytes ?? await File(result.files.first.path!).readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      for (final table in excel.tables.keys) {
        final sheet = excel.tables[table]!;
        for (int r = 1; r < sheet.maxRows; r++) {
          final row = sheet.row(r);
          if (row.isEmpty) continue;

          try {
            String? dateStr, amountStr, categoryStr;
            if (row.length >= 4 && _parseDate(row[1]?.value?.toString() ?? '') != null) {
              dateStr = row[1]?.value?.toString();
              amountStr = row[2]?.value?.toString();
              categoryStr = row[3]?.value?.toString();
            } else if (row.length >= 3 && _parseDate(row[0]?.value?.toString() ?? '') != null) {
              dateStr = row[0]?.value?.toString();
              amountStr = row[1]?.value?.toString();
              categoryStr = row[2]?.value?.toString();
            }

            if (dateStr == null || amountStr == null || categoryStr == null) continue;

            final date = _parseDate(dateStr);
            if (date == null) continue;

            final amount = _parseAmount(amountStr);
            if (amount == null) continue;

            totalRows++;
            if (preview.length < 5) {
              preview.add(_createPreviewExpense(date, amount, categoryStr));
            }
          } catch (e, st) {
            reportNonFatal(e, st, 'excel_import.preview.xlsx_row');
          }
        }
      }
    }

    if (totalRows == 0) throw Exception('No valid data found. Ensure columns are: Date (DD/MM/YYYY), Amount, Category.');

    return (
      fileName: fileName,
      totalRows: totalRows,
      preview: preview,
      files: files,
      isCsv: isCsv,
    );
  }

  /// Performs the actual import
  Future<void> runImport({
    required String fileName,
    required List<PlatformFile> files,
    required bool isCsv,
    required Function(double progress) onProgress,
  }) async {
    final userId = _ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (userId == null) throw Exception('Not authenticated');

    final List<Expense> allExpenses = [];
    final jobId = const Uuid().v4();

    if (isCsv) {
      for (final file in files) {
        final bytes = await File(file.path!).readAsBytes();
        final csvString = utf8.decode(bytes);
        final fields = csv.decode(csvString);
        
        for (int i = 1; i < fields.length; i++) {
        final row = fields[i];
        if (row.length < 3) continue;

        try {
          String? dateStr, amountStr, categoryStr;
          if (row.length >= 4 && _parseDate(row[1]?.toString() ?? '') != null) {
            dateStr = row[1]?.toString();
            amountStr = row[2]?.toString();
            categoryStr = row[3]?.toString();
          } else if (row.length >= 3 && _parseDate(row[0]?.toString() ?? '') != null) {
            dateStr = row[0]?.toString();
            amountStr = row[1]?.toString();
            categoryStr = row[2]?.toString();
          }

          if (dateStr == null || amountStr == null || categoryStr == null) continue;

          final date = _parseDate(dateStr);
          if (date == null) continue;

          final amount = _parseAmount(amountStr);
          if (amount == null) continue;

          allExpenses.add(Expense(
            id: '',
            userId: userId,
            categoryId: _parseCategory(categoryStr),
            amount: amount,
            date: date,
            importJobId: jobId,
            createdAt: DateTime.now(),
          ));
        } catch (e, st) {
          reportNonFatal(e, st, 'excel_import.run.csv_row');
        }
        }
      }
    } else {
      final bytes = await File(files.first.path!).readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      for (final table in excel.tables.keys) {
        final sheet = excel.tables[table]!;
        for (int r = 1; r < sheet.maxRows; r++) {
          final row = sheet.row(r);
          if (row.isEmpty) continue;

          try {
            String? dateStr, amountStr, categoryStr;
            if (row.length >= 4 && _parseDate(row[1]?.value?.toString() ?? '') != null) {
              dateStr = row[1]?.value?.toString();
              amountStr = row[2]?.value?.toString();
              categoryStr = row[3]?.value?.toString();
            } else if (row.length >= 3 && _parseDate(row[0]?.value?.toString() ?? '') != null) {
              dateStr = row[0]?.value?.toString();
              amountStr = row[1]?.value?.toString();
              categoryStr = row[2]?.value?.toString();
            }

            if (dateStr == null || amountStr == null || categoryStr == null) continue;

            final date = _parseDate(dateStr);
            if (date == null) continue;

            final amount = _parseAmount(amountStr);
            if (amount == null) continue;

            allExpenses.add(Expense(
              id: '',
              userId: userId,
              categoryId: _parseCategory(categoryStr),
              amount: amount,
              date: date,
              importJobId: jobId,
              createdAt: DateTime.now(),
            ));
          } catch (e, st) {
            reportNonFatal(e, st, 'excel_import.run.xlsx_row');
          }
        }
      }
    }

    if (allExpenses.isEmpty) return;

    // 1. Create ImportJob record
    final job = ImportJob(
      id: jobId,
      userId: userId,
      fileName: fileName,
      rowCount: allExpenses.length,
      createdAt: DateTime.now(),
    );
    await _ref.read(importJobRepositoryProvider).insert(job);

    // 2. Chunk Insert
    const batchSize = 500;
    for (var i = 0; i < allExpenses.length; i += batchSize) {
      final end = (i + batchSize < allExpenses.length) ? i + batchSize : allExpenses.length;
      final batch = allExpenses.sublist(i, end);
      
      await _ref.read(expenseRepositoryProvider).bulkInsert(batch);
      
      onProgress(end / allExpenses.length);
    }
  }

  DateTime? _parseDate(String dateStr) {
    try {
      final cleanedDate = dateStr.replaceAll('-', '/');
      return DateFormat('dd/MM/yyyy').parse(cleanedDate);
    } catch (_) {
      final maybeDate = DateTime.tryParse(dateStr);
      if (maybeDate != null) return maybeDate;
    }
    return null;
  }

  Money? _parseAmount(String amountStr) {
    return Money.tryParse(amountStr.replaceAll(RegExp(r'[^0-9.\-]'), ''));
  }

  Expense _createPreviewExpense(DateTime date, Money amount, String categoryStr) {
    return Expense(
      id: '',
      userId: '',
      categoryId: categoryStr.trim(),
      amount: amount,
      date: date,
      createdAt: DateTime.now(),
    );
  }

  String _parseCategory(String raw) {
    final search = raw.trim().toLowerCase();
    if (search.isEmpty) return 'other';
    for (final cat in _ref.read(categoryProvider)) {
      if (cat.id.toLowerCase() == search || cat.name.toLowerCase() == search) {
        return cat.id;
      }
    }
    // Return original raw string trimmed for custom categories to stay custom
    return raw.trim();
  }
}


final excelImportServiceProvider = Provider<ExcelImportService>((ref) {
  return ExcelImportService(ref);
});
