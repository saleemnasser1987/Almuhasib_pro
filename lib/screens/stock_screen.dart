import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../services/report_pdf.dart';
import '../utils/formatters.dart';

int _int(Object? v) => (v as num).toInt();
String _qty(int milli) => AppFormatters.formatQtyMilli(milli);

/// الجرد: قائمة الأصناف وقيمة المخزون بالتكلفة.
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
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
        columns: ['id', 'name', 'stock_milli', 'avg_cost_minor'],
        where: 'active=1 AND is_service=0',
        orderBy: 'name');
    if (mounted) setState(() => rows = result);
  }

  int _value(Map<String, Object?> r) =>
      _int(r['stock_milli']) * _int(r['avg_cost_minor']) ~/ 1000;

  @override
  Widget build(BuildContext context) {
    final shown = rows.where((r) => '${r['name']}'.contains(query)).toList();
    final total = rows.fold<int>(0, (sum, r) => sum + _value(r));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الجرد وحركة الأصناف')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'بحث باسم الصنف', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => query = v.trim()),
            ),
          ),
          Text('قيمة المخزون بالتكلفة: ${AppFormatters.formatMoneyMinor(total)}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) => ListTile(
                title: Text('${shown[i]['name']}'),
                subtitle: Text('الرصيد: ${_qty(_int(shown[i]['stock_milli']))}'),
                trailing: Text(AppFormatters.formatMoneyMinor(_value(shown[i]))),
                onTap: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ProductMovementScreen(
                              id: _int(shown[i]['id']), name: '${shown[i]['name']}')));
                  await _load();
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// حركة صنف واحد مع تسوية الجرد.
class ProductMovementScreen extends StatefulWidget {
  const ProductMovementScreen({super.key, required this.id, required this.name});
  final int id;
  final String name;
  @override
  State<ProductMovementScreen> createState() => _ProductMovementScreenState();
}

class _ProductMovementScreenState extends State<ProductMovementScreen> {
  List<Map<String, Object?>> moves = [];
  int stock = 0;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final product =
        await db.query('products', where: 'id=?', whereArgs: [widget.id]);
    final result = await db.rawQuery('''
      SELECT m.note, m.source, m.qty_delta_milli, datetime(m.created_at,'localtime') AS at,
        COALESCE(s.invoice_number, p.invoice_number) AS invoice
      FROM inventory_movements m
      LEFT JOIN sale_items si ON si.id=m.sale_item_id
      LEFT JOIN sales s ON s.id=si.sale_id
      LEFT JOIN purchase_items pi ON pi.id=m.purchase_item_id
      LEFT JOIN purchases p ON p.id=pi.purchase_id
      WHERE m.product_id=? ORDER BY m.id DESC
    ''', [widget.id]);
    if (mounted) {
      setState(() {
        stock = _int(product.single['stock_milli']);
        moves = result;
      });
    }
  }

  Future<void> _adjust() async {
    var text = '';
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسوية الجرد'),
        content: TextField(
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: 'الكمية الفعلية (المسجلة ${_qty(stock)})'),
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, text), child: const Text('اعتماد')),
        ],
      ),
    );
    final value = double.tryParse((input ?? '').trim());
    if (value == null || !value.isFinite || value < 0 || saving) return;
    saving = true;
    final actual = (value * 1000).round();
    try {
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final product = (await txn.query('products',
                where: 'id=?', whereArgs: [widget.id]))
            .single;
        final diff = actual - _int(product['stock_milli']);
        if (diff == 0) return;
        await txn.update('products', {'stock_milli': actual},
            where: 'id=?', whereArgs: [widget.id]);
        final movement = await txn.insert('inventory_movements',
            {'product_id': widget.id, 'source': 'adjustment', 'qty_delta_milli': diff});
        final amount = diff.abs() * _int(product['avg_cost_minor']) ~/ 1000;
        if (amount == 0) return;
        final accounts = await ChartOfAccounts.ensureDefaults(txn);
        final entry = await txn.insert('journal_entries', {
          'reference': 'ADJ-$movement',
          'description': 'تسوية جرد: ${widget.name}',
        });
        final inventory = accounts[ChartOfAccounts.inventoryCode]!;
        final difference = accounts[ChartOfAccounts.inventoryAdjustmentCode]!;
        for (final (account, debit, credit) in [
          (diff > 0 ? inventory : difference, amount, 0),
          (diff > 0 ? difference : inventory, 0, amount),
        ]) {
          await txn.insert('journal_lines', {
            'entry_id': entry,
            'account_id': account,
            'debit_minor': debit,
            'credit_minor': credit,
          });
        }
      });
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت التسوية: $e')));
      }
    } finally {
      saving = false;
    }
  }

  Future<void> _print() async {
    var balance = stock;
    final rows = <List<String>>[];
    for (final m in moves) {
      final delta = _int(m['qty_delta_milli']);
      rows.add([
        '${m['at']}'.substring(0, 16),
        '${m['note'] ?? labels[m['source']] ?? m['source']} ${m['invoice'] ?? ''}',
        delta > 0 ? _qty(delta) : '',
        delta < 0 ? _qty(-delta) : '',
        _qty(balance),
      ]);
      balance -= delta;
    }
    try {
      await exportTable(
        context,
        'حركة الصنف: ${widget.name}',
        ['الرصيد قبل أول حركة: ${_qty(balance)}', 'الرصيد الحالي: ${_qty(stock)}'],
        ['التاريخ', 'البيان', 'وارد', 'صادر', 'الرصيد'],
        rows.reversed.toList(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت الطباعة: $e')));
      }
    }
  }

  static const labels = {
    'opening': 'رصيد افتتاحي',
    'sale': 'بيع',
    'purchase': 'شراء',
    'adjustment': 'تسوية جرد',
    'return': 'مرتجع',
  };

  @override
  Widget build(BuildContext context) {
    var balance = stock;
    final lines = <Widget>[];
    for (final m in moves) {
      final delta = _int(m['qty_delta_milli']);
      lines.add(ListTile(
        title: Text('${m['note'] ?? labels[m['source']] ?? m['source']} ${m['invoice'] ?? ''}'),
        subtitle: Text('${'${m['at']}'.substring(0, 16)}\nالرصيد بعدها: ${_qty(balance)}'),
        trailing: Text('${delta > 0 ? '+' : '-'}${_qty(delta.abs())}',
            style: TextStyle(
                fontSize: 16, color: delta > 0 ? Colors.greenAccent : Colors.orange)),
      ));
      balance -= delta;
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.name), actions: [
          IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: _print),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _adjust,
            icon: const Icon(Icons.fact_check),
            label: const Text('تسوية الجرد')),
        body: ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          ListTile(title: Text('الرصيد الحالي: ${_qty(stock)}')),
          const Divider(),
          if (lines.isEmpty) const ListTile(title: Text('لا توجد حركات مسجلة')),
          ...lines,
        ]),
      ),
    );
  }
}
