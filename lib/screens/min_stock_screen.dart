import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../utils/formatters.dart';

class MinStockScreen extends StatefulWidget {
  const MinStockScreen({super.key});
  @override
  State<MinStockScreen> createState() => _MinStockScreenState();
}

class _MinStockScreenState extends State<MinStockScreen> {
  List<Map<String, Object?>> rows = [];
  String query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final result = await db.query('products',
        columns: ['id', 'name', 'stock_milli', 'min_stock_milli'],
        where: 'active=1 AND is_service=0',
        orderBy: 'name');
    if (mounted) setState(() => rows = result);
  }

  Future<void> _edit(Map<String, Object?> row) async {
    var text = '';
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${row['name']}'),
        content: TextField(
 style: const TextStyle(color: Colors.black87),
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'نبّهني عند هذه الكمية أو أقل'),
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, text), child: const Text('حفظ')),
        ],
      ),
    );
    final value = double.tryParse((input ?? '').trim());
    if (value == null || !value.isFinite || value < 0) return;
    final db = await AppDatabase.instance.database;
    await db.update('products', {'min_stock_milli': (value * 1000).round()},
        where: 'id=?', whereArgs: [row['id']]);
    await _load();
  }

  String _qty(Object? milli) => AppFormatters.formatQtyMilli((milli as num).toInt());

  @override
  Widget build(BuildContext context) {
    final shown = rows.where((r) => '${r['name']}'.contains(query)).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('حدود المخزون')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
 style: const TextStyle(color: Colors.black87),
              decoration: const InputDecoration(
                  labelText: 'بحث باسم الصنف', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => query = v.trim()),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) => ListTile(
                title: Text('${shown[i]['name']}'),
                subtitle: Text('المتوفر: ${_qty(shown[i]['stock_milli'])}'),
                trailing: Text('الحد: ${_qty(shown[i]['min_stock_milli'])}'),
                onTap: () => _edit(shown[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
