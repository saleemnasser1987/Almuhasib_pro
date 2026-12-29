import 'dart:io';
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../repositories/settings_repository.dart';

const _phonesKey = 'store_phones';

Future<void> editStorePhones(m.BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  var text = prefs.getString(_phonesKey) ?? '';
  final value = await m.showDialog<String>(
    context: context,
    builder: (ctx) => m.AlertDialog(
      title: const m.Text('أرقام التواصل والعنوان'),
      content: m.TextFormField(
        initialValue: text,
        maxLines: 2,
        onChanged: (v) => text = v,
      ),
      actions: [
        m.TextButton(onPressed: () => m.Navigator.pop(ctx), child: const m.Text('إلغاء')),
        m.FilledButton(
            onPressed: () => m.Navigator.pop(ctx, text), child: const m.Text('حفظ')),
      ],
    ),
  );
  if (value != null) await prefs.setString(_phonesKey, value.trim());
}

Future<Uint8List> _build(String title, List<String> summary, List<String> headers,
    List<List<String>> rows) async {
  final base = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
  final phones = (await SharedPreferences.getInstance()).getString(_phonesKey) ?? '';
  final teal = PdfColor.fromHex('#14555A');
  final amber = PdfColor.fromHex('#F2B544');
  final pale = PdfColor.fromHex('#EEF5F4');
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    maxPages: 500,
    textDirection: pw.TextDirection.rtl,
    theme: pw.ThemeData.withFont(base: base, bold: bold),
    build: (_) => [
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(14),
        color: teal,
        child: pw.Column(children: [
          pw.Text(SettingsRepository.instance.notifier.value.storeNameAr,
              style: pw.TextStyle(font: bold, fontSize: 20, color: PdfColors.white)),
          if (phones.isNotEmpty)
            pw.Text(phones, style: pw.TextStyle(fontSize: 11, color: amber)),
        ]),
      ),
      pw.Container(width: double.infinity, height: 4, color: amber),
      pw.SizedBox(height: 14),
      pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 15, color: teal)),
      pw.SizedBox(height: 8),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(10),
        color: pale,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [for (final line in summary) pw.Text(line)],
        ),
      ),
      pw.SizedBox(height: 10),
      pw.TableHelper.fromTextArray(
        headers: headers.reversed.toList(),
        data: [for (final r in rows) r.reversed.toList()],
        headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
        headerDecoration: pw.BoxDecoration(color: teal),
        oddRowDecoration: pw.BoxDecoration(color: pale),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignment: pw.Alignment.centerRight,
        border: pw.TableBorder.all(color: PdfColors.grey300),
      ),
    ],
  ));
  return doc.save();
}

/// يعرض خيارات الطباعة والمشاركة. الأعمدة تُمرَّر من اليمين إلى اليسار.
Future<void> exportTable(m.BuildContext context, String title, List<String> summary,
    List<String> headers, List<List<String>> rows) async {
  final choice = await m.showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => m.SafeArea(
      child: m.Column(mainAxisSize: m.MainAxisSize.min, children: [
        for (final (key, label, icon) in [
          ('pdf', 'مشاركة PDF (واتساب وغيره)', m.Icons.picture_as_pdf),
          ('image', 'مشاركة كصورة', m.Icons.image),
          ('print', 'طباعة', m.Icons.print),
          ('phones', 'تعديل أرقام التواصل', m.Icons.phone),
        ])
          m.ListTile(
            leading: m.Icon(icon),
            title: m.Text(label, textDirection: m.TextDirection.rtl),
            onTap: () => m.Navigator.pop(ctx, key),
          ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'phones') return editStorePhones(context);
  final bytes = await _build(title, summary, headers, rows);
  if (choice == 'print') {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: '$title.pdf');
    return;
  }
  final dir = Directory.systemTemp.path;
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final files = <XFile>[];
  if (choice == 'pdf') {
    final file = await File('$dir/doc_$stamp.pdf').writeAsBytes(bytes);
    files.add(XFile(file.path, mimeType: 'application/pdf'));
  } else {
    var page = 0;
    await for (final raster in Printing.raster(bytes, dpi: 144)) {
      final file = await File('$dir/doc_${stamp}_${page++}.png')
          .writeAsBytes(await raster.toPng());
      files.add(XFile(file.path, mimeType: 'image/png'));
    }
  }
  await Share.shareXFiles(files, text: title);
}
