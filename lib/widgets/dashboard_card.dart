import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/database/app_database.dart';
import '../screens/backup_screen.dart';
import '../repositories/settings_repository.dart';
import '../utils/formatters.dart';

/// ملخص اليوم وتنبيه نواقص المخزون في الشاشة الرئيسية.
class DashboardCard extends StatefulWidget {
  const DashboardCard({super.key});
  @override
  State<DashboardCard> createState() => _DashboardCardState();
}

class _DashboardCardState extends State<DashboardCard> {
  int count = 0, sales = 0, profit = 0;
  List<Map<String, Object?>> low = [];
  bool failed = false, backupDue = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // إعادة التحميل عند الرجوع إلى الشاشة الرئيسية
    if (ModalRoute.of(context)?.isCurrent ?? true) _load();
  }

  Future<void> _load() async {
    try {
      final db = await AppDatabase.instance.database;
      const today = "s.status='posted' AND "
          "date(s.created_at,'localtime')=date('now','localtime')";
      final s = (await db.rawQuery(
              'SELECT COUNT(*) c, COALESCE(SUM(total_minor),0) t FROM sales s WHERE $today'))
          .first;
      final cost = (await db.rawQuery(
              'SELECT COALESCE(SUM(i.cost_minor_snapshot*i.qty_milli/1000),0) k '
              'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE $today'))
          .first;
      final ret = (await db.rawQuery(
              'SELECT COALESCE(SUM(amount_minor),0) a, COALESCE(SUM(cost_minor),0) k '
              "FROM sale_returns WHERE date(created_at,'localtime')=date('now','localtime')"))
          .first;
      final rows = await db.rawQuery(
          'SELECT name, stock_milli FROM products '
          'WHERE active=1 AND is_service=0 AND stock_milli<=min_stock_milli '
          'ORDER BY stock_milli, name');
      final last = DateTime.tryParse(
          (await SharedPreferences.getInstance()).getString('last_backup_at') ?? '');
      final due = last == null || DateTime.now().difference(last).inDays >= 3;
      if (!mounted) return;
      setState(() {
        count = (s['c'] as num).toInt();
        sales = (s['t'] as num).toInt() - (ret['a'] as num).toInt();
        profit = sales - (cost['k'] as num).toInt() + (ret['k'] as num).toInt();
        low = rows;
        failed = false;
        backupDue = due;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Widget _stat(String label, String value) => Expanded(
        child: Column(children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(value,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ]),
      );

  void _showLow() => showModalBottomSheet<void>(
        context: context,
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            children: [
              for (final r in low)
                ListTile(
                  title: Text('${r['name']}'),
                  trailing: Text(AppFormatters.formatQtyMilli((r['stock_milli'] as num).toInt())),
                ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return TextButton(onPressed: _load, child: const Text('تعذر تحميل الملخص، أعد المحاولة'));
    }
    return Card(
      color: const Color(0xFF17393E),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            _stat('مبيعات اليوم', AppFormatters.formatMoneyMinor(sales)),
            _stat('الربح الإجمالي', AppFormatters.formatMoneyMinor(profit)),
            _stat('الفواتير', '$count'),
          ]),
          if (backupDue)
            TextButton.icon(
              onPressed: () async {
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const BackupScreen()));
                await _load();
              },
              icon: const Icon(Icons.backup, color: Colors.orange),
              label: const Text('حان وقت أخذ نسخة احتياطية',
                  style: TextStyle(color: Colors.orange)),
            ),
          if (low.isNotEmpty && SettingsRepository.instance.notifier.value.lowStockAlert)
            TextButton.icon(
              onPressed: _showLow,
              icon: const Icon(Icons.warning_amber, color: Colors.orange),
              label: Text('أصناف قاربت على النفاد: ${low.length}',
                  style: const TextStyle(color: Colors.orange)),
            ),
        ]),
      ),
    );
  }
}
