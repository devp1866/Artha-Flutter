import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../features/accounts/providers/account_provider.dart';
import '../../features/categories/providers/category_provider.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/incomes/models/income.dart';

final csvExportServiceProvider = Provider((ref) => CsvExportService(ref));

class CsvExportService {
  final Ref _ref;
  CsvExportService(this._ref);

  Future<void> exportExpenses(
    List<Expense> expenses, {
    List<Income> incomes = const [],
  }) async {
    final categories = _ref.read(categoryProvider);
    final accounts = _ref.read(accountsProvider).valueOrNull ?? const [];
    final accountNames = {for (final a in accounts) a.id: a.name};

    final rows = <List<dynamic>>[
      ['Date', 'Amount', 'Category', 'Account', 'Type', 'Tags', 'Note'],
    ];

    for (final expense in expenses) {
      final category = categories.firstWhere(
        (c) => c.id == expense.categoryId,
        orElse: () => categories.first,
      );
      final expenseTags = expense.tags.map((t) => t.name).join(', ');
      final accountName = expense.accountId != null
          ? (accountNames[expense.accountId] ?? '')
          : '';

      rows.add([
        DateFormat('yyyy-MM-dd').format(expense.date),
        expense.amount.toDecimalString(),
        category.name,
        accountName,
        'Expense',
        expenseTags,
        expense.note ?? '',
      ]);
    }

    for (final income in incomes) {
      final accountName = income.accountId != null
          ? (accountNames[income.accountId] ?? '')
          : '';
      rows.add([
        DateFormat('yyyy-MM-dd').format(income.date),
        income.amount.toDecimalString(),
        income.source,
        accountName,
        'Income',
        '',
        income.note ?? '',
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
    await Share.shareXFiles([XFile(file.path)], text: 'Artha Financial Export');
  }
}
