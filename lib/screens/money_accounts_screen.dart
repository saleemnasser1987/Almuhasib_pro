import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../services/report_pdf.dart';
import '../utils/formatters.dart';
import '../widgets/money_account_picker.dart';

/// أرصدة الصناديق والبنوك من دفتر اليومية، مع كشف كل حساب.
class MoneyAccountsScreen extends StatefulWidget {
  const MoneyAccountsScreen({super.key});
  @override
  State<MoneyAccountsScreen> createState() => _MoneyAccountsScreenState();
}

class _MoneyAccountsScreenState extends State<MoneyAccountsScreen> {
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final result = await db.rawQuery('''
      SELECT a.id, CASE a.code WHEN '1020' THEN 'تحويلات بلا بنك محدد' ELSE a.name END AS name,
        a.code, COALESCE(SUM(l.debit_minor-l.credit_minor),0) AS balance
      FROM accounts a LEFT JOIN journal_lines l ON l.account_id=a.id
      WHERE $moneyAccountsWhere OR code='1020'
      GROUP BY a.id ORDER BY a.code''');
    final shown =
        result.where((r) => r['code'] != '1020' || r['balance'] != 0).toList();
    if (mounted) setState(() => rows = shown);
  }

  Future<void> _statement(Map<String, Object?> account) async {
    final db = await AppDatabase.instance.database;
    final lines = await db.rawQuery('''
      SELECT datetime(e.created_at,'localtime') AS at, e.description,
        l.debit_minor, l.credit_minor
      FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id
      WHERE l.account_id=? ORDER BY e.created_at, e.id''', [account['id']]);
    if (!mounted) return;
    String money(int v) => v == 0 ? '' : AppFormatters.formatMoneyMinor(v);
    var balance = 0;
    final table = <List<String>>[];
    for (final l in lines) {
      final inMinor = l['debit_minor'] as int, out = l['credit_minor'] as int;
      balance += inMinor - out;
      table.add([
        '${l['at']}'.substring(0, 10),
        '${l['description'] ?? ''}',
        money(inMinor),
        money(out),
        AppFormatters.formatMoneyMinor(balance),
      ]);
    }
    await exportTable(
      context,
      'كشف ${account['name']}',
      ['الرصيد الحالي: ${AppFormatters.formatMoneyMinor(balance)}'],
      ['التاريخ', 'البيان', 'وارد', 'صادر', 'الرصيد'],
      table,
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('أرصدة الصناديق والبنوك')),
          body: ListView(children: [
            for (final r in rows)
              ListTile(
                title: Text('${r['name']}'),
                trailing: Text(
                    AppFormatters.formatMoneyMinor((r['balance'] as num).toInt())),
                onTap: () => _statement(r),
              ),
          ]),
        ),
      );
}
