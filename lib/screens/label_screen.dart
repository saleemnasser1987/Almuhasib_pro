import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/database/app_database.dart';
import '../repositories/settings_repository.dart';
import '../services/label_printer.dart';

class LabelScreen extends StatefulWidget {
  const LabelScreen({super.key});
  @override
  State<LabelScreen> createState() => _LabelScreenState();
}

class _LabelScreenState extends State<LabelScreen> {
  List<Map<String, Object?>> products = [];
  Map<String, Object?>? product;
  final note = TextEditingController();
  Uint8List? preview;
  int copies = 1, drawing = 0;
  bool busy = false, invert = false;
  String? printer, printerName;
  Map<String, Object> style = {...labelDefaults};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('products',
        columns: ['id', 'name', 'barcode'], where: 'active=1', orderBy: 'name');
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final saved = prefs.getString('label_style');
    setState(() {
      if (saved != null) {
        style = {...labelDefaults, ...Map<String, Object>.from(jsonDecode(saved) as Map)};
      }
      note.text = prefs.getString('label_note') ?? '';
      products = rows;
      printer = prefs.getString('label_printer');
      printerName = prefs.getString('label_printer_name');
      invert = prefs.getBool('label_invert') ?? false;
    });
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _set(String key, Object value) async {
    setState(() => style = {...style, key: value});
    (await SharedPreferences.getInstance()).setString('label_style', jsonEncode(style));
    await _draw();
  }

  Widget _slider(String label, String key, double low, double high, {double step = 1}) {
    final value = (style[key] as num).toDouble().clamp(low, high);
    return Row(children: [
      SizedBox(width: 110, child: Text('$label: ${value.toStringAsFixed(step < 1 ? 1 : 0)}')),
      Expanded(
        child: Slider(
          value: value,
          min: low,
          max: high,
          divisions: ((high - low) / step).round(),
          onChanged: (v) => _set(key, v),
        ),
      ),
    ]);
  }

  Widget _toggle(String label, String key) => SwitchListTile(
      title: Text(label), value: style[key] == true, onChanged: (v) => _set(key, v));

  Future<void> _calibrate() async {
    if (printer == null) return _say('اختر الطابعة');
    setState(() => busy = true);
    try {
      if (!await _permitted()) return;
      if (!await PrintBluetoothThermal.connect(macPrinterAddress: printer!)) {
        throw StateError('تعذر الاتصال بالطابعة');
      }
      await PrintBluetoothThermal.writeBytes(calibrationJob(style));
      await Future<void>.delayed(const Duration(seconds: 4));
      await PrintBluetoothThermal.disconnect;
    } catch (e) {
      if (mounted) _say(e is StateError ? e.message : 'تعذرت المعايرة: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<ui.Image> _render() => renderLabel(
        style: style,
        store: SettingsRepository.instance.notifier.value.storeNameAr,
        product: '${product!['name']}',
        code: '${product!['barcode']}',
        extra: note.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList(),
      );

  Future<void> _draw() async {
    if (product == null) return;
    final turn = ++drawing;
    final image = await _render();
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    if (mounted && turn == drawing) setState(() => preview = png.buffer.asUint8List());
  }

  /// الصنف بلا باركود يأخذ رقماً ثابتاً يُحفظ، ليقرأه ماسح فاتورة البيع.
  Future<void> _select(int? id) async {
    if (id == null) return;
    var row = products.firstWhere((p) => p['id'] == id);
    if ('${row['barcode'] ?? ''}'.isEmpty) {
      try {
        final code = 'ALM${'$id'.padLeft(6, '0')}';
        final db = await AppDatabase.instance.database;
        await db.update('products', {'barcode': code}, where: 'id=?', whereArgs: [id]);
        row = {...row, 'barcode': code};
        products = [for (final p in products) p['id'] == id ? row : p];
      } catch (e) {
        if (mounted) _say('تعذر إنشاء باركود للصنف: $e');
        return;
      }
    }
    product = row;
    await _draw();
  }

  Future<bool> _permitted() async {
    final result =
        await [Permission.bluetoothConnect, Permission.bluetoothScan].request();
    if (result.values.every((s) => s.isGranted)) return true;
    if (mounted) _say('اسمح للتطبيق بالأجهزة القريبة من إعدادات الهاتف');
    return false;
  }

  Future<void> _choosePrinter() async {
    try {
      if (!await _permitted()) return;
      final devices = await PrintBluetoothThermal.pairedBluetooths;
      if (!mounted) return;
      final picked = await showDialog<BluetoothInfo>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('الطابعات المقترنة'),
          children: [
            if (devices.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('اقرن الطابعة أولاً من إعدادات البلوتوث في الهاتف')),
            for (final d in devices)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: Text('${d.name}\n${d.macAdress}'),
              ),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('label_printer', picked.macAdress);
      await prefs.setString('label_printer_name', picked.name);
      setState(() {
        printer = picked.macAdress;
        printerName = picked.name;
      });
    } catch (e) {
      if (mounted) _say('تعذر عرض الأجهزة: $e');
    }
  }

  Future<void> _print() async {
    if (product == null) return _say('اختر الصنف');
    if (printer == null) return _say('اختر الطابعة');
    setState(() => busy = true);
    try {
      if (!await _permitted()) return;
      final job = await tsplJob(await _render(), style, copies: copies, invert: invert);
      if (!await PrintBluetoothThermal.connect(macPrinterAddress: printer!)) {
        throw StateError('تعذر الاتصال. شغّل الطابعة وأغلق OpenLabel');
      }
      final sent = await PrintBluetoothThermal.writeBytes(job);
      await Future<void>.delayed(const Duration(seconds: 2));
      await PrintBluetoothThermal.disconnect;
      if (mounted) _say(sent ? 'أُرسل الملصق إلى الطابعة' : 'لم تستقبل الطابعة البيانات');
    } catch (e) {
      if (mounted) _say(e is StateError ? e.message : 'تعذرت الطباعة: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('طباعة الباركود')),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            ListTile(
              leading: const Icon(Icons.bluetooth),
              title: Text(printerName ?? 'اختر الطابعة'),
              onTap: _choosePrinter,
            ),
            DropdownMenu<int>(
              expandedInsets: EdgeInsets.zero,
              enableFilter: true,
              requestFocusOnTap: true,
              label: const Text('ابحث عن الصنف'),
              dropdownMenuEntries: [
                for (final p in products)
                  DropdownMenuEntry(value: p['id'] as int, label: '${p['name']}'),
              ],
              onSelected: _select,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(
                  labelText: 'نصوص إضافية، كل سطر على حدة (السعر، الضمان...)'),
              onChanged: (v) async {
                (await SharedPreferences.getInstance()).setString('label_note', v);
                await _draw();
              },
            ),
            if (preview != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Image.memory(preview!, gaplessPlayback: true),
              ),
            ExpansionTile(title: const Text('تنسيق الملصق'), children: [
              DropdownButtonFormField<String>(
                initialValue: '${style['font']}',
                key: ValueKey(style['font']),
                decoration: const InputDecoration(labelText: 'الخط'),
                items: const [
                  DropdownMenuItem(value: 'Cairo', child: Text('القاهرة')),
                  DropdownMenuItem(value: 'sans-serif', child: Text('خط الهاتف')),
                  DropdownMenuItem(value: 'serif', child: Text('نسخ')),
                  DropdownMenuItem(value: 'monospace', child: Text('ثابت العرض')),
                ],
                onChanged: (v) => _set('font', v!),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'qr', label: Text('رمز QR')),
                  ButtonSegment(value: 'bars', label: Text('باركود خطي')),
                ],
                selected: {'${style['type']}'},
                onSelectionChanged: (v) => _set('type', v.first),
              ),
              _toggle('خط عريض', 'bold'),
              _toggle('إظهار اسم المحل', 'showStore'),
              _toggle('إظهار الرمز', 'showCode'),
              _slider('اسم المحل', 'storeSize', 14, 32),
              _slider('اسم المنتج', 'productSize', 14, 32),
              _slider('النصوص', 'noteSize', 14, 30),
              _slider('حجم الرمز', 'codeSize', 64, 144),
              TextButton(
                  onPressed: () async {
                    style = {...labelDefaults};
                    await _set('font', 'Cairo');
                  },
                  child: const Text('استعادة التنسيق الافتراضي')),
            ]),
            ExpansionTile(title: const Text('ضبط الورق والطابعة'), children: [
              OutlinedButton.icon(
                onPressed: busy ? null : _calibrate,
                icon: const Icon(Icons.straighten),
                label: const Text('معايرة الورق (نفذها أولاً)'),
              ),
              _slider('إزاحة رأسية', 'y', -14, 14, step: 0.5),
              _slider('إزاحة أفقية', 'x', -5, 5, step: 0.5),
              _slider('الفراغ (ملم)', 'gap', 1, 4, step: 0.5),
              _slider('الغمقان', 'density', 1, 15),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                  onPressed: copies > 1 ? () => setState(() => copies--) : null,
                  icon: const Icon(Icons.remove)),
              Text('عدد النسخ: $copies'),
              IconButton(
                  onPressed: copies < 100 ? () => setState(() => copies++) : null,
                  icon: const Icon(Icons.add)),
            ]),
            SwitchListTile(
              title: const Text('عكس الألوان (إذا خرج الملصق أسود)'),
              value: invert,
              onChanged: (v) async {
                setState(() => invert = v);
                (await SharedPreferences.getInstance()).setBool('label_invert', v);
              },
            ),
            FilledButton.icon(
              onPressed: busy ? null : _print,
              icon: const Icon(Icons.print),
              label: Text(busy ? 'جاري الطباعة...' : 'طباعة'),
            ),
          ]),
        ),
      );
}
