import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:barcode/barcode.dart';
import 'package:flutter/painting.dart';

/// ملصق 38×28 ملم على طابعة 203dpi (ثماني نقاط لكل ملم).
const labelWidth = 304, labelHeight = 224;

const labelDefaults = <String, Object>{
  'font': 'Cairo', 'type': 'qr', 'bold': true, 'showStore': true, 'showCode': true,
  'storeSize': 21.0, 'productSize': 19.0, 'noteSize': 18.0, 'codeSize': 104.0,
  'x': 0.0, 'y': 0.0, 'gap': 2.0, 'density': 8.0,
};

Future<ui.Image> renderLabel({
  required Map<String, Object> style,
  required String store,
  required String product,
  required String code,
  required List<String> extra,
}) async {
  double n(String key) => (style[key] as num).toDouble();
  TextPainter text(String value, double size) {
    late TextPainter painter;
    do {
      painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
              color: const Color(0xFF000000),
              fontFamily: '${style['font']}',
              fontSize: size,
              height: 1.15,
              fontWeight: style['bold'] == true ? FontWeight.w800 : FontWeight.w500),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 296);
      size -= 1;
    } while (painter.didExceedMaxLines && size > 12);
    return painter;
  }

  final top = [if (style['showStore'] == true) text(store, n('storeSize'))];
  final bottom = [
    text(product, n('productSize')),
    for (final line in extra) text(line, n('noteSize')),
  ];
  final textHeight = [...top, ...bottom].fold<double>(0, (h, p) => h + p.height);
  // يصغر الرمز أولاً حتى يبقى كل شيء داخل ملصق واحد
  final codeHeight = style['showCode'] == true
      ? max(64.0, min(n('codeSize'), 208 - textHeight)).floorToDouble()
      : 0.0;
  final total = textHeight + codeHeight + 4;
  final scale = min(1.0, 212 / total);

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 304, 224), Paint()..color = const Color(0xFFFFFFFF));
  canvas.translate(n('x') * 8 + 152 * (1 - scale), (224 - total * scale) / 2);
  canvas.scale(scale);
  var y = 0.0;
  void lines(List<TextPainter> painters) {
    for (final p in painters) {
      p.paint(canvas, Offset((304 - p.width) / 2, y));
      y += p.height;
    }
  }

  lines(top);
  if (codeHeight > 0) {
    y += 2;
    final qr = style['type'] == 'qr';
    final width = qr ? codeHeight : 272.0;
    final black = Paint()
      ..color = const Color(0xFF000000)
      ..isAntiAlias = false;
    final barcode = qr ? Barcode.qrCode() : Barcode.code128();
    for (final e in barcode.make(code, width: width, height: codeHeight)) {
      if (e is BarcodeBar && e.black) {
        canvas.drawRect(
            Rect.fromLTWH((304 - width) / 2 + e.left, y + e.top, e.width, e.height), black);
      }
    }
    y += codeHeight + 2;
  }
  lines(bottom);
  return recorder.endRecording().toImage(labelWidth, labelHeight);
}

String _setup(Map<String, Object> style) =>
    'SIZE 38 mm,28 mm\r\nGAP ${style['gap']} mm,0 mm\r\n';

/// يجعل الطابعة تقيس طول الملصق والفراغ بين الملصقات.
List<int> calibrationJob(Map<String, Object> style) =>
    ascii.encode('${_setup(style)}GAPDETECT\r\n');

/// أوامر TSPL: الصورة النقطية حيث البت 0 أسود.
Future<List<int>> tsplJob(ui.Image image, Map<String, Object> style,
    {int copies = 1, bool invert = false}) async {
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  const rowBytes = labelWidth ~/ 8;
  final bitmap = List<int>.filled(rowBytes * labelHeight, 0xFF);
  for (var y = 0; y < labelHeight; y++) {
    for (var x = 0; x < labelWidth; x++) {
      final i = (y * labelWidth + x) * 4;
      final light = (rgba.getUint8(i) * 3 + rgba.getUint8(i + 1) * 6 + rgba.getUint8(i + 2)) ~/ 10;
      // عتبة مرتفعة حتى لا تضيع نقاط الحروف
      if (light < 180) bitmap[y * rowBytes + x ~/ 8] &= ~(0x80 >> (x % 8)) & 0xFF;
    }
  }
  final shift = ((style['y'] as num) * 8).round();
  return [
    ...ascii.encode('${_setup(style)}DENSITY ${(style['density'] as num).round()}\r\n'
        'DIRECTION 1\r\nSHIFT $shift\r\nCLS\r\nBITMAP 0,0,$rowBytes,$labelHeight,0,'),
    if (invert) ...bitmap.map((b) => b ^ 0xFF) else ...bitmap,
    ...ascii.encode('\r\nPRINT 1,$copies\r\n'),
  ];
}
