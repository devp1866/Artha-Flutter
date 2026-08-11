import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/expenses/models/expense.dart';
import '../../../core/categories/app_categories.dart';
import '../../features/categories/providers/category_provider.dart';
import '../../features/categories/providers/category_provider.dart';

class ReportService {
  static Future<void> generateAndPrintReport(List<Expense> expenses, String title, WidgetRef ref) async {
    final pdf = pw.Document();

    final totalSpent = expenses.fold(0.0, (s, e) => s + e.amount);

    // Category breakdown
    final Map<String, double> catTotals = {};
    for (var e in expenses) {
      catTotals[e.categoryId] = (catTotals[e.categoryId] ?? 0) + e.amount;
    }
    final sortedCats = catTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Artha Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                  pw.Text(title, style: const pw.TextStyle(fontSize: 16, color: PdfColors.grey700)),
                ]
              ),
            ),
            pw.SizedBox(height: 20),
            
            // Summary
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Total Spent', style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                  pw.Text('\$${totalSpent.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 10),
                  pw.Text('Total Transactions: ${expenses.length}', style: const pw.TextStyle(fontSize: 14)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Category Breakdown
            pw.Text('Category Breakdown', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Category', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Amount', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                  ],
                ),
                ...sortedCats.map((e) {
                  final cat = ref.read(categoryProvider.notifier).byId(e.key);
                  return pw.TableRow(
                    children: [
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(cat.name)),
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('\$${e.value.toStringAsFixed(2)}')),
                    ],
                  );
                }),
              ]
            ),
            pw.SizedBox(height: 30),

            // Itemized list
            pw.Text('Itemized Transactions', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Date', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Category', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Note', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                    pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Amount', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                  ],
                ),
                ...expenses.map((e) {
                  final cat = ref.read(categoryProvider.notifier).byId(e.categoryId);
                  return pw.TableRow(
                    children: [
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(DateFormat('MMM d, yyyy').format(e.date))),
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(cat.name)),
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(e.note ?? '-')),
                      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('\$${e.amount.toStringAsFixed(2)}')),
                    ],
                  );
                }),
              ],
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'artha_report.pdf',
    );
  }
}
