import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';

Future<Uint8List> buildReportPdf(
    Repo repo, DateTime from, DateTime to, Unit unit, String label,
    {bool gregorian = false}) async {
  final regular =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
  final bold =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
  final totals = await repo.totals(from, to);
  final transactions =
      (await repo.transactions(from, to)).where((t) => !t.ignored).toList();
  final categories = {for (final c in await repo.allCategories()) c.id: c.name};
  final spending = await repo.categorySpend(from, to);
  final document = pw.Document();
  document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      textDirection: pw.TextDirection.rtl,
      header: (_) => pw.Header(level: 0, child: pw.Text('باگت · گزارش $label')),
      footer: (context) => pw.Text(
          '${context.pageNumber} / ${context.pagesCount}',
          textDirection: pw.TextDirection.ltr),
      build: (_) => [
            pw.Text('درآمد ${money(totals.income, unit)} ${unitLabel(unit)}'),
            pw.Text('خرج ${money(totals.expense, unit)} ${unitLabel(unit)}'),
            pw.Text(
                'تراز ${money(totals.balance, unit, sign: true)} ${unitLabel(unit)}'),
            pw.SizedBox(height: 20),
            pw.Text('خرج دسته‌ها', style: pw.TextStyle(font: bold)),
            pw.SizedBox(height: 10),
            for (final entry in spending.entries)
              pw.Text(
                  '${categories[entry.key] ?? 'بدون دسته'}  ${money(entry.value, unit)} ${unitLabel(unit)}'),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
                headers: [
                  'تاریخ',
                  'عنوان',
                  'دسته',
                  'نوع',
                  'مبلغ ${unitLabel(unit)}'
                ],
                data: [
                  for (final t in transactions)
                    [
                      displayDate(t.occurredAt, gregorian),
                      t.title,
                      categories[t.categoryId] ?? 'بدون دسته',
                      t.investment ? 'سرمایه‌گذاری' : t.kind.label,
                      money(t.amount, unit)
                    ]
                ],
                headerStyle: pw.TextStyle(font: bold),
                cellStyle: pw.TextStyle(font: regular, fontSize: 10),
                cellAlignment: pw.Alignment.centerRight,
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey200)),
          ]));
  return document.save();
}

Future<void> exportReport(
    Repo repo, DateTime from, DateTime to, Unit unit, String label,
    {bool gregorian = false}) async {
  await Printing.sharePdf(
      bytes: await buildReportPdf(repo, from, to, unit, label,
          gregorian: gregorian),
      filename: 'baguette-report-${from.millisecondsSinceEpoch}.pdf');
}
