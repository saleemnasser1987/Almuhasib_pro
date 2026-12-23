import '../core/database/app_database.dart';

class ReportsRepository {
  final AppDatabase _db = AppDatabase.instance;

  // ملخص - يستثني الملغاة
  Future<Map<String, int>> getSummary() async {
    final db = await _db.database;
    final sales = await db.rawQuery(
        "SELECT COALESCE(SUM(total_minor),0) AS t FROM sales WHERE status = 'posted'");
    final purchases = await db.rawQuery(
        "SELECT COALESCE(SUM(total_minor),0) AS t FROM purchases WHERE status = 'posted'");
    return {
      'sales_total': (sales.first['t'] as int?) ?? 0,
      'purchases_total': (purchases.first['t'] as int?) ?? 0,
    };
  }

  // دفتر الكاش - من cash_transactions فقط، مو UNION
  // هذا يصلح خطأ Expected 3 Actual 6
  // لأن القراءة من مكانين كانت تعد كل حركة مرتين
  Future<List<Map<String, dynamic>>> getCashLedger() async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_transactions',
      orderBy: 'id ASC',
    );
    var running = 0;
    return rows.map((r) {
      final amount = (r['amount_minor'] as int?) ?? 0;
      if (r['direction'] == 'in') {
        running += amount;
      } else {
        running -= amount;
      }
      return {
        ...r,
        'running_balance_minor': running,
      };
    }).toList();
  }

  Future<int> getCashBalance() async {
    final ledger = await getCashLedger();
    if (ledger.isEmpty) return 0;
    return (ledger.last['running_balance_minor'] as int?) ?? 0;
  }
}
