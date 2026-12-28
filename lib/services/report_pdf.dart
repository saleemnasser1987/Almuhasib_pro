import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// تقرير جدولي عربي. الأعمدة تُمرَّر من اليمين إلى اليسار.
Future<void> printTable(String title, List<String> summary, List<String> headers,
    List<List<String>> rows) async {
  final base = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 500,
    textDirection: pw.TextDirection.rtl,
    theme: pw.ThemeData.withFont(base: base, bold: bold),
    build: (_) => [
      pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 16)),
      pw.SizedBox(height: 6),
      for (final line in summary) pw.Text(line),
      pw.SizedBox(height: 10),
      pw.TableHelper.fromTextArray(
        headers: headers.reversed.toList(),
        data: [for (final r in rows) r.reversed.toList()],
        headerStyle: pw.TextStyle(font: bold, fontSize: 9),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignment: pw.Alignment.centerRight,
      ),
    ],
  ));
  await Printing.layoutPdf(onLayout: (_) async => doc.save(), name: '$title.pdf');
}
