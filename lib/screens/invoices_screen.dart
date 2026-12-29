import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../services/report_pdf.dart';
import '../utils/formatters.dart';
import 'sales_return_screen.dart';

/// سجل الفواتير، الأحدث أولاً. الضغط على فاتورة يعرض بنودها للإرجاع.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key, this.purchase = false});
  final bool purchase;
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Map<String, Object?>> rows = [];
  String query = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final table = widget.purchase ? 'purchases' : 'sales';
    final items = widget.purchase ? 'purchase_items' : 'sale_items';
    final key = widget.purchase ? 'purchase_id' : 'sale_id';
    final result = await db.rawQuery('''
      SELECT x.id, x.paid_minor, x.invoice_number, x.total_minor, x.status,
        datetime(x.created_at,'localtime') AS at,
        CASE x.party_type
          WHEN 'customer' THEN (SELECT name FROM customers WHERE id=x.party_id)
          WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id=x.party_id)
        END AS party,
        (SELECT GROUP_CONCAT(description, '، ') FROM $items WHERE $key=x.id) AS goods
      FROM $table x ORDER BY x.id DESC
    ''');
    if (mounted) {
      setState(() {
        rows = result;
        loading = false;
      });
    }
  }

  Future<void> _share(Map<String, Object?> r) async {
    final db = await AppDatabase.instance.database;
    final items = await db.query(widget.purchase ? 'purchase_items' : 'sale_items',
        where: widget.purchase ? 'purchase_id=?' : 'sale_id=?', whereArgs: [r['id']]);
    if (!mounted) return;
    String money(num v) => AppFormatters.formatMoneyMinor(v.toInt());
    final total = r['total_minor'] as int, paid = r['paid_minor'] as int;
    await exportTable(
      context,
      '${widget.purchase ? 'فاتورة شراء' : 'فاتورة بيع'} ${r['invoice_number']}',
      [
        'الاسم: ${r['party'] ?? 'نقدي'}',
        'التاريخ: ${'${r['at']}'.substring(0, 16)}',
        'الإجمالي: ${money(total)}',
        'المدفوع عند الفاتورة: ${money(paid)}',
        'المتبقي من الفاتورة: ${money(total - paid)}',
      ],
      ['الصنف', 'الكمية', 'سعر الوحدة', 'الإجمالي'],
      [
        for (final item in items)
          [
            '${item['description']}',
            AppFormatters.formatQtyMilli(item['qty_milli'] as int),
            money((item['line_total_minor'] as int) * 1000 / (item['qty_milli'] as int)),
            money(item['line_total_minor'] as int),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = rows
        .where((r) => '${r['invoice_number']} ${r['party'] ?? 'نقدي'} ${r['goods']} ${r['at']}'
            .toLowerCase()
            .contains(query.toLowerCase()))
        .toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.purchase ? 'فواتير المشتريات' : 'فواتير المبيعات')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'رقم الفاتورة أو الاسم أو الصنف أو التاريخ',
                  prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => query = v.trim()),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text(loading ? 'جاري التحميل...' : 'لا توجد فواتير'))
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final r = shown[i];
                      final posted = r['status'] == 'posted';
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: ListTile(
                          enabled: posted,
                          title: Text('${r['party'] ?? 'نقدي'} (${r['invoice_number']})'),
                          subtitle: Text(
                              '${r['goods'] ?? ''}\n${'${r['at']}'.substring(0, 16)}'
                              '${posted ? '' : ' - ملغاة'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          trailing: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(AppFormatters.formatMoneyMinor(
                                (r['total_minor'] as num).toInt())),
                            InkWell(
                              onTap: () => _share(r),
                              child: const Icon(Icons.share),
                            ),
                          ]),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SalesReturnScreen(
                                  purchase: widget.purchase,
                                  number: '${r['invoice_number']}'),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
