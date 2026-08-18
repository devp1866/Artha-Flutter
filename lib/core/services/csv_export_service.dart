import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/categories/providers/category_provider.dart';
import '../../features/tags/providers/tag_provider.dart';

final csvExportServiceProvider = Provider((ref) => CsvExportService(ref));

class CsvExportService {
  final Ref _ref;
  CsvExportService(this._ref);

  Future<void> exportExpenses(List<Expense> expenses) async {
    final categories = _ref.read(categoryProvider);
    final tags = _ref.read(tagsProvider).valueOrNull ?? [];

    List<List<dynamic>> rows = [];
    
    // Header
    rows.add([
      'Date',
      'Amount',
      'Category',
      'Type',
      'Tags',
      'Note'
    ]);

    for (var expense in expenses) {
      final category = categories.firstWhere(
        (c) => c.id == expense.categoryId,
        orElse: () => categories.first,
      );
      
      final expenseTags = expense.tags.map((t) => t.name).join(', ');

      rows.add([
        DateFormat('yyyy-MM-dd').format(expense.date),
        expense.amount,
        category.name,
        'Expense',
        expenseTags,
        expense.note ?? '',
      ]);
    }

    final csv = rows.map((r) => r.map((c) {
      final s = c.toString().replaceAll('"', '""');
      if (s.contains(',') || s.contains('"') || s.contains('\n')) {
        return '"$s"';
      }
      return s;
    }).join(',')).join('\n');

    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/artha_export_$dateStr.csv');
    
    await file.writeAsString(csv);
    await Share.shareXFiles([XFile(file.path)], text: 'Artha Expenses Export');
  }
}
