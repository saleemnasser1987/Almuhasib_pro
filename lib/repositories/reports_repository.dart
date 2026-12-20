import 'dart:async';
import '../core/database/app_database.dart';

class CompanySummaryReport {
  final int salesTotalMinor;
  final int purchasesTotalMinor;
  final int expensesTotalMinor;
  final int cogsMinor;
  final int cashBalanceMinor;
  final int receivablesMinor;
  final int payablesMinor;
  final int netProfitMinor;

  const CompanySummaryReport({
    required this.salesTotalMinor,
    required this.purchasesTotalMinor,
    required this.expensesTotalMinor,
    required this.cogsMinor,
    required this.cashBalanceMinor,
    required this.receivablesMinor,
    required this.payablesMinor,
    required this.netProfitMinor,
  });
}

class CashLedgerRow {
  final int id;
  final String direction; // 'in' | 'out'
  final int amountMinor;
  final int runningBalanceMinor;
  final String description;
  final String createdAt;

  const CashLedgerRow({
    required this.id,
    required this.direction,
    required this.amountMinor,
    required this.runningBalanceMinor,
    required this.description,
    required this.createdAt,
  });
}

class ReportsRepository {
  final AppDatabase _db;

  ReportsRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  /// ملخص الشركة المالي من الفواتير المعتمدة فقط (status = 'posted').
  /// يحسب تكلفة البضاعة المباعة (COGS) من cost_minor_snapshot في sale_items.
  Future<CompanySummaryReport> getCompanySummary() async {
    final db = await _db.database;

    final salesRows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(total_minor), 0) AS total_sales,
        COALESCE(SUM(total_minor - paid_minor), 0) AS receivables
      FROM sales
      WHERE status = 'posted'
    ''');
    final salesTotalMinor = (salesRows.first['total_sales'] as int?) ?? 0;
    final receivablesMinor = (salesRows.first['receivables'] as int?) ?? 0;

    final cogsRows = await db.rawQuery('''
      SELECT COALESCE(
        SUM(CAST(ROUND((si.qty_milli * si.cost_minor_snapshot) / 1000.0) AS INTEGER)),
        0
      ) AS cogs
      FROM sale_items si
      INNER JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'posted'
    ''');
    final cogsMinor = (cogsRows.first['cogs'] as int?) ?? 0;

    final purRows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(total_minor), 0) AS total_purchases,
        COALESCE(SUM(total_minor - paid_minor), 0) AS payables
      FROM purchases
      WHERE status = 'posted'
    ''');
    final purchasesTotalMinor = (purRows.first['total_purchases'] as int?) ?? 0;
    final payablesMinor = (purRows.first['payables'] as int?) ?? 0;

    final expRows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount_minor), 0) AS total_expenses
      FROM expenses
    ''');
    final expensesTotalMinor = (expRows.first['total_expenses'] as int?) ?? 0;

    final cashRows = await db.rawQuery('''
      SELECT COALESCE(
        SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
        0
      ) AS cash_balance
      FROM cash_transactions
    ''');
    final cashBalanceMinor = (cashRows.first['cash_balance'] as int?) ?? 0;

    final netProfitMinor = salesTotalMinor - cogsMinor - expensesTotalMinor;

    return CompanySummaryReport(
      salesTotalMinor: salesTotalMinor,
      purchasesTotalMinor: purchasesTotalMinor,
      expensesTotalMinor: expensesTotalMinor,
      cogsMinor: cogsMinor,
      cashBalanceMinor: cashBalanceMinor,
      receivablesMinor: receivablesMinor,
      payablesMinor: payablesMinor,
      netProfitMinor: netProfitMinor,
    );
  }

  /// كشف حركة الصندوق مع رصيد تراكمي دقيق لكل سطر.
  Future<List<CashLedgerRow>> getCashLedger() async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_transactions',
      orderBy: 'id ASC',
    );

    int running = 0;
    final result = <CashLedgerRow>[];
    for (final r in rows) {
      final dir = (r['direction'] as String?) ?? 'in';
      final amount = (r['amount_minor'] as int?) ?? 0;
      running += dir == 'in' ? amount : -amount;

      result.add(
        CashLedgerRow(
          id: r['id'] as int,
          direction: dir,
          amountMinor: amount,
          runningBalanceMinor: running,
          description: (r['description'] as String?) ?? '',
          createdAt: (r['created_at'] as String?) ?? '',
        ),
      );
    }

    return result;
  }

  /// قائمة الفواتير حسب النوع مع استبعاد المسودات والملغاة افتراضياً.
  Future<List<Map<String, dynamic>>> getPostedSales() async {
    final db = await _db.database;
    return db.query(
      'sales',
      where: "status = 'posted'",
      orderBy: 'id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getPostedPurchases() async {
    final db = await _db.database;
    return db.query(
      'purchases',
      where: "status = 'posted'",
      orderBy: 'id DESC',
    );
  }
}
