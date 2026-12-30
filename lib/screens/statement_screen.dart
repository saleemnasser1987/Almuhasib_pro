import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../services/report_pdf.dart';
import '../utils/formatters.dart';

/// كشف حساب تفصيلي: الرصيد الافتتاحي ثم كل العمليات مع الرصيد بعد كل عملية.
class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key});
  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  String type = 'customer';
  List<Map<String, Object?>> parties = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(type == 'customer' ? 'customers' : 'suppliers',
        columns: ['id', 'name', 'opening_balance_minor'], orderBy: 'name');
    if (mounted) setState(() => parties = rows);
  }

  String _money(int v) => AppFormatters.formatMoneyMinor(v, showSymbol: false);

  Future<void> _print(Map<String, Object?> party) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final db = await AppDatabase.instance.database;
      final args = [type, party['id']];
      const items = "(SELECT GROUP_CONCAT(description || ' × ' || (qty_milli/1000.0), '، ') FROM";
      const match = 'WHERE x.party_type=? AND x.party_id=?';
      // side: +1 للبيع و -1 للشراء من منظور ما لنا على الطرف
      final ops = await db.rawQuery('''
        SELECT x.created_at AS at, 'بيع ' || x.invoice_number AS label,
          $items sale_items WHERE sale_id=x.id) AS goods,
          x.total_minor AS total, x.paid_minor AS paid, x.total_minor-x.paid_minor AS effect
        FROM sales x $match AND x.status='posted'
        UNION ALL
        SELECT x.created_at, 'شراء ' || x.invoice_number,
          $items purchase_items WHERE purchase_id=x.id),
          x.total_minor, x.paid_minor, x.paid_minor-x.total_minor
        FROM purchases x $match AND x.status='posted'
        UNION ALL
        SELECT r.created_at, 'مرتجع بيع ' || x.invoice_number,
          i.description || ' × ' || (r.qty_milli/1000.0),
          r.amount_minor, r.amount_minor-r.credit_minor, -r.credit_minor
        FROM sale_returns r JOIN sales x ON x.id=r.sale_id
          JOIN sale_items i ON i.id=r.sale_item_id $match
        UNION ALL
        SELECT r.created_at, 'مرتجع شراء ' || x.invoice_number,
          i.description || ' × ' || (r.qty_milli/1000.0),
          r.amount_minor, r.amount_minor-r.credit_minor, r.credit_minor
        FROM purchase_returns r JOIN purchases x ON x.id=r.purchase_id
          JOIN purchase_items i ON i.id=r.purchase_item_id $match
        UNION ALL
        SELECT x.created_at,
          (CASE x.voucher_type WHEN 'receipt' THEN 'سند قبض ' ELSE 'سند صرف ' END) || x.voucher_number,
          x.description, x.amount_minor, x.amount_minor,
          CASE x.voucher_type WHEN 'receipt' THEN -x.amount_minor ELSE x.amount_minor END
        FROM vouchers x $match AND x.sale_id IS NULL AND x.purchase_id IS NULL AND x.voided=0
        ORDER BY at
      ''', [...args, ...args, ...args, ...args, ...args]);
      final sign = type == 'customer' ? 1 : -1;
      final opening = (party['opening_balance_minor'] as int?) ?? 0;
      var balance = opening;
      final rows = <List<String>>[
        ['', 'الرصيد الافتتاحي', '', '', _money(opening)],
      ];
      for (final op in ops) {
        balance += sign * (op['effect'] as int);
        rows.add([
          '${op['at']}'.substring(0, 10),
          '${op['label']}\n${op['goods'] ?? ''}',
          _money(op['total'] as int),
          _money(op['paid'] as int),
          _money(balance),
        ]);
      }
      if (!mounted) return;
      await exportTable(
        context,
        'كشف حساب ${type == 'customer' ? 'العميل' : 'المورد'}: ${party['name']}',
        [
          'الرصيد الحالي: ${AppFormatters.formatMoneyMinor(balance)}',
          type == 'customer' ? 'الموجب: مبلغ لنا عليه' : 'الموجب: مبلغ له علينا',
        ],
        ['التاريخ', 'البيان', 'القيمة', 'المدفوع أو المردود', 'الرصيد'],
        rows,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر إعداد الكشف: $e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('طباعة كشف حساب')),
          body: Column(children: [
            if (busy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'customer', label: Text('العملاء')),
                  ButtonSegment(value: 'supplier', label: Text('الموردون')),
                ],
                selected: {type},
                onSelectionChanged: (v) {
                  setState(() {
                    type = v.first;
                    parties = [];
                  });
                  _load();
                },
              ),
            ),
            Expanded(
              child: ListView(children: [
                for (final p in parties)
                  ListTile(
                    title: Text('${p['name']}'),
                    trailing: const Icon(Icons.print),
                    onTap: () => _print(p),
                  ),
              ]),
            ),
          ]),
        ),
      );
}
