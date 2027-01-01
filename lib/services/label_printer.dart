import 'dart:convert';
import 'dart:ui' as ui;
import 'package:barcode/barcode.dart';
import 'package:flutter/painting.dart';

/// ملصق 38×28 ملم على طابعة 203dpi (ثماني نقاط لكل ملم).
const labelWidth = 304, labelHeight = 224;

Future<ui.Image> renderLabel({
  required String store,
  required String product,
  required String code,
  String note = '',
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 304, 224), Paint()..color = const Color(0xFFFFFFFF));

  // يصغّر الخط حتى يتسع النص في سطر واحد
  void line(String text, double top, double size, {bool bold = true}) {
    if (text.isEmpty) return;
    late TextPainter painter;
    do {
      painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
              color: const Color(0xFF000000),
              fontFamily: 'Cairo',
              fontSize: size,
              height: 1.2,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 296);
      size -= 1;
    } while (painter.didExceedMaxLines && size > 13);
    painter.paint(canvas, Offset((304 - painter.width) / 2, top));
  }

  line(store, 0, 22);
  final black = Paint()
    ..color = const Color(0xFF000000)
    ..isAntiAlias = false;
  for (final e in Barcode.qrCode().make(code, width: 112, height: 112)) {
    if (e is BarcodeBar && e.black) {
      canvas.drawRect(
          Rect.fromLTWH(96 + e.left, 40 + e.top, e.width, e.height), black);
    }
  }
  line(product, 156, 19);
  line(note, 188, 17, bold: false);
  return recorder.endRecording().toImage(labelWidth, labelHeight);
}

/// أوامر TSPL: الصورة النقطية حيث البت 0 أسود.
Future<List<int>> tsplJob(ui.Image image, {int copies = 1, bool invert = false}) async {
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  const rowBytes = labelWidth ~/ 8;
  final bitmap = List<int>.filled(rowBytes * labelHeight, 0xFF);
  for (var y = 0; y < labelHeight; y++) {
    for (var x = 0; x < labelWidth; x++) {
      final i = (y * labelWidth + x) * 4;
      final light = (rgba.getUint8(i) * 3 + rgba.getUint8(i + 1) * 6 + rgba.getUint8(i + 2)) ~/ 10;
      if (light < 150) bitmap[y * rowBytes + x ~/ 8] &= ~(0x80 >> (x % 8)) & 0xFF;
    }
  }
  return [
    ...ascii.encode('SIZE 38 mm,28 mm\r\nGAP 2 mm,0 mm\r\nDIRECTION 1\r\nCLS\r\n'
        'BITMAP 0,0,$rowBytes,$labelHeight,0,'),
    if (invert) ...bitmap.map((b) => b ^ 0xFF) else ...bitmap,
    ...ascii.encode('\r\nPRINT 1,$copies\r\n'),
  ];
}
