import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../services/report_pdf.dart';
import '../utils/formatters.dart';

class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key});
  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen> {
  late DateTimeRange range;
  List<(String, int)> lines = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    range = DateTimeRange(start: today, end: today);
    _load();
  }

  String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<void> _load() async {
    final asked = range;
    final db = await AppDatabase.instance.database;
    final args = [_day(asked.start), _day(asked.end)];
    String within(String column) => "date($column,'localtime') BETWEEN ? AND ?";
    Future<int> sum(String sql) async =>
        ((await db.rawQuery(sql, args)).first.values.first as num? ?? 0).toInt();
    final sales = await sum(
        "SELECT SUM(total_minor) FROM sales WHERE status='posted' AND ${within('created_at')}");
    final returns = await sum(
        'SELECT SUM(amount_minor) FROM sale_returns WHERE ${within('created_at')}');
    final sold = await sum(
        'SELECT SUM(i.cost_minor_snapshot*i.qty_milli/1000) FROM sale_items i '
        "JOIN sales s ON s.id=i.sale_id WHERE s.status='posted' AND ${within('s.created_at')}");
    final returned = await sum(
        'SELECT SUM(cost_minor) FROM sale_returns WHERE ${within('created_at')}');
    final expenses =
        await sum('SELECT SUM(amount_minor) FROM expenses WHERE ${within('created_at')}');
    final stockLoss = await sum('SELECT SUM(l.debit_minor-l.credit_minor) FROM journal_lines l '
        'JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id '
        "WHERE a.code='${ChartOfAccounts.inventoryAdjustmentCode}' AND ${within('e.created_at')}");
    final repairs = await sum('SELECT SUM(l.credit_minor-l.debit_minor) FROM journal_lines l '
        'JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id '
        "WHERE a.code='4350' AND ${within('e.created_at')}");
    final parts = await sum('SELECT SUM(l.debit_minor) FROM journal_lines l '
        'JOIN journal_entries e ON e.id=l.entry_id '
        "WHERE e.reference LIKE 'REPPART-%' AND ${within('e.created_at')}");
    final net = sales - returns;
    final cost = sold - returned;
    if (mounted && asked == range) {
      setState(() => lines = [
            ('المبيعات', sales),
            ('مرتجعات المبيعات', returns),
            ('صافي المبيعات', net),
            ('تكلفة البضاعة المباعة', cost),
            ('مجمل الربح', net - cost),
            ('إيرادات الصيانة المحصّلة', repairs),
            ('تكلفة قطع الصيانة', parts),
            ('المصاريف', expenses),
            ('فروقات الجرد (خسارة)', stockLoss),
            ('صافي الربح', net - cost + repairs - parts - expenses - stockLoss),
          ]);
    }
  }

  void _show(DateTimeRange value) {
    setState(() {
      range = value;
      lines = [];
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final period = '${_day(range.start)} إلى ${_day(range.end)}';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تقرير الأرباح'), actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: lines.isEmpty
                ? null
                : () => exportTable(context, 'تقرير الأرباح', ['الفترة: $period'], [
                      'البند',
                      'المبلغ'
                    ], [
                      for (final (label, value) in lines)
                        [label, AppFormatters.formatMoneyMinor(value)],
                    ]),
          ),
        ]),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          Wrap(spacing: 8, children: [
            OutlinedButton(
                onPressed: () => _show(DateTimeRange(start: today, end: today)),
                child: const Text('اليوم')),
            OutlinedButton(
                onPressed: () => _show(
                    DateTimeRange(start: DateTime(now.year, now.month), end: today)),
                child: const Text('هذا الشهر')),
            OutlinedButton(
                onPressed: () async {
                  final picked = await showDateRangePicker(
                      context: context, firstDate: DateTime(2020), lastDate: today);
                  if (picked != null && mounted) _show(picked);
                },
                child: const Text('فترة محددة')),
          ]),
          ListTile(title: Text(period)),
          for (final (label, value) in lines)
            ListTile(
              title: Text(label),
              trailing: Text(AppFormatters.formatMoneyMinor(value)),
            ),
        ]),
      ),
    );
  }
}
