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

    final salesRows = await db.rawQuery("""
      SELECT
        COALESCE(SUM(total_minor), 0) AS total_sales,
        COALESCE(SUM(total_minor - paid_minor), 0) AS receivables
      FROM sales
      WHERE status = 'posted'
    """);
    final salesTotalMinor = (salesRows.first['total_sales'] as int?) ?? 0;
    final receivablesMinor = (salesRows.first['receivables'] as int?) ?? 0;

    final cogsRows = await db.rawQuery("""
      SELECT COALESCE(
        SUM(CAST(ROUND((si.qty_milli * si.cost_minor_snapshot) / 1000.0) AS INTEGER)),
        0
      ) AS cogs
      FROM sale_items si
      INNER JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'posted'
    """);
    final cogsMinor = (cogsRows.first['cogs'] as int?) ?? 0;

    final purRows = await db.rawQuery("""
      SELECT
        COALESCE(SUM(total_minor), 0) AS total_purchases,
        COALESCE(SUM(total_minor - paid_minor), 0) AS payables
      FROM purchases
      WHERE status = 'posted'
    """);
    final purchasesTotalMinor = (purRows.first['total_purchases'] as int?) ?? 0;
    final payablesMinor = (purRows.first['payables'] as int?) ?? 0;

    final expRows = await db.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS total_expenses
      FROM expenses
    """);
    final expensesTotalMinor = (expRows.first['total_expenses'] as int?) ?? 0;

    final cashRows = await db.rawQuery("""
      SELECT COALESCE(
        SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
        0
      ) AS cash_balance
      FROM cash_transactions
    """);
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

  /// قائمة الفواتير المعتمدة فقط (استبعاد المسودات والملغاة).
  Future<List<Map<String, Object?>>> getPostedSales() async {
    final db = await _db.database;
    return db.query(
      'sales',
      where: "status = 'posted'",
      orderBy: 'id DESC',
    );
  }

  Future<List<Map<String, Object?>>> getPostedPurchases() async {
    final db = await _db.database;
    return db.query(
      'purchases',
      where: "status = 'posted'",
      orderBy: 'id DESC',
    );
  }

  /// بنود فواتير المبيعات المعتمدة من SQLite.
  Future<List<Map<String, Object?>>> getPostedSaleItems() async {
    final db = await _db.database;
    return db.rawQuery("""
      SELECT
        si.id,
        si.sale_id,
        si.product_id,
        si.description,
        si.qty_milli,
        si.unit_price_minor,
        si.cost_minor_snapshot,
        s.invoice_number,
        s.created_at AS sale_date,
        COALESCE(p.name, si.description, '') AS product_name
      FROM sale_items si
      INNER JOIN sales s ON s.id = si.sale_id
      LEFT JOIN products p ON p.id = si.product_id
      WHERE s.status = 'posted'
      ORDER BY s.id DESC, si.id ASC
    """);
  }

  /// بنود فواتير المشتريات المعتمدة من SQLite.
  Future<List<Map<String, Object?>>> getPostedPurchaseItems() async {
    final db = await _db.database;
    return db.rawQuery("""
      SELECT
        pi.id,
        pi.purchase_id,
        pi.product_id,
        pi.description,
        pi.qty_milli,
        pi.unit_cost_minor,
        pu.invoice_number,
        pu.created_at AS purchase_date,
        COALESCE(p.name, pi.description, '') AS product_name
      FROM purchase_items pi
      INNER JOIN purchases pu ON pu.id = pi.purchase_id
      LEFT JOIN products p ON p.id = pi.product_id
      WHERE pu.status = 'posted'
      ORDER BY pu.id DESC, pi.id ASC
    """);
  }

  /// جرد المخزون الحالي من جدول products.
  Future<List<Map<String, Object?>>> getInventoryStock() async {
    final db = await _db.database;
    return db.query('products', orderBy: 'id DESC');
  }

  /// قائمة المصروفات من جدول expenses.
  Future<List<Map<String, Object?>>> getExpenses() async {
    final db = await _db.database;
    return db.query('expenses', orderBy: 'id DESC');
  }

  /// أرصدة العملاء أو الموردين المحسوبة من الفواتير المعتمدة (status = 'posted').
  Future<List<Map<String, Object?>>> getPartyBalances({required bool isCustomer}) async {
    final db = await _db.database;
    if (isCustomer) {
      return db.rawQuery("""
        SELECT
          c.id,
          c.name,
          MAX(s.created_at) AS last_date,
          COALESCE(SUM(CASE WHEN s.status = 'posted' THEN (s.total_minor - s.paid_minor) ELSE 0 END), 0) AS balance_minor,
          COUNT(CASE WHEN s.status = 'posted' THEN 1 END) AS invoice_count
        FROM customers c
        LEFT JOIN sales s ON s.customer_id = c.id
        GROUP BY c.id, c.name
        HAVING balance_minor != 0
        ORDER BY balance_minor DESC
      """);
    } else {
      return db.rawQuery("""
        SELECT
          sup.id,
          sup.name,
          MAX(p.created_at) AS last_date,
          COALESCE(SUM(CASE WHEN p.status = 'posted' THEN (p.total_minor - p.paid_minor) ELSE 0 END), 0) AS balance_minor,
          COUNT(CASE WHEN p.status = 'posted' THEN 1 END) AS invoice_count
        FROM suppliers sup
        LEFT JOIN purchases p ON p.supplier_id = sup.id
        GROUP BY sup.id, sup.name
        HAVING balance_minor != 0
        ORDER BY balance_minor DESC
      """);
    }
  }

  /// حركة العملاء أو الموردين (عدد الفواتير المعتمدة وإجمالي القيمة).
  Future<List<Map<String, Object?>>> getPartyMovement({required bool isCustomer}) async {
    final db = await _db.database;
    if (isCustomer) {
      return db.rawQuery("""
        SELECT
          c.id,
          c.name,
          MAX(s.created_at) AS last_date,
          COUNT(s.id) AS invoice_count,
          COALESCE(SUM(s.total_minor), 0) AS total_minor
        FROM customers c
        INNER JOIN sales s ON s.customer_id = c.id AND s.status = 'posted'
        GROUP BY c.id, c.name
        ORDER BY invoice_count DESC, total_minor DESC
      """);
    } else {
      return db.rawQuery("""
        SELECT
          sup.id,
          sup.name,
          MAX(p.created_at) AS last_date,
          COUNT(p.id) AS invoice_count,
          COALESCE(SUM(p.total_minor), 0) AS total_minor
        FROM suppliers sup
        INNER JOIN purchases p ON p.supplier_id = sup.id AND p.status = 'posted'
        GROUP BY sup.id, sup.name
        ORDER BY invoice_count DESC, total_minor DESC
      """);
    }
  }
}
