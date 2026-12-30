import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

class CashLedgerRow {
  final int id;
  final String direction; // in | out
  final String paymentMethod;
  final int amountMinor;
  final int? saleId;
  final int? purchaseId;
  final int? expenseId;
  final String? description;
  final String? createdAt;
  final int runningBalanceMinor;

  const CashLedgerRow({
    required this.id,
    required this.direction,
    required this.paymentMethod,
    required this.amountMinor,
    this.saleId,
    this.purchaseId,
    this.expenseId,
    this.description,
    this.createdAt,
    required this.runningBalanceMinor,
  });
}

class CompanySummaryReport {
  final int totalSales;
  final int totalPurchases;
  final int totalCogs;
  final int totalExpenses;
  final int netProfit;
  final int cashBalance;
  final int bankBalance;
  final int totalReceivable;
  final int totalPayable;

  const CompanySummaryReport({
    required this.totalSales,
    required this.totalPurchases,
    required this.totalCogs,
    required this.totalExpenses,
    required this.netProfit,
    required this.cashBalance,
    required this.bankBalance,
    required this.totalReceivable,
    required this.totalPayable,
  });
}

class PartyBalance {
  final String partyType;
  final int partyId;
  final String partyName;
  final int balanceMinor;

  const PartyBalance({
    required this.partyType,
    required this.partyId,
    required this.partyName,
    required this.balanceMinor,
  });
}

class ReportsRepository {
  final Database? _database;
  final AppDatabase? _appDb;

  ReportsRepository({Database? database, AppDatabase? appDatabase})
      : _database = database,
        _appDb = appDatabase;

  Future<Database> get _db async {
    final db = _database;
    if (db != null) return db;
    final appDb = _appDb;
    if (appDb != null) return appDb.database;
    return AppDatabase.instance.database;
  }

  Future<int> _sum(String sql, [List<Object?> args = const []]) async {
    final db = await _db;
    final r = await db.rawQuery(sql, args);
    return (r.first.values.first as int?) ?? 0;
  }

  Future<CompanySummaryReport> getCompanySummary() async {
    final sales = await _sum(
      "SELECT COALESCE(SUM(total_minor),0) - (SELECT COALESCE(SUM(amount_minor),0) FROM sale_returns) FROM sales WHERE status='posted'",
    );
    final purchases = await _sum(
      "SELECT COALESCE(SUM(total_minor),0) - (SELECT COALESCE(SUM(amount_minor),0) FROM purchase_returns) FROM purchases WHERE status='posted'",
    );
    final cogs = await _sum('''
      SELECT COALESCE(SUM(si.qty_milli * si.cost_minor_snapshot / 1000), 0)
        - (SELECT COALESCE(SUM(cost_minor),0) FROM sale_returns)
      FROM sale_items si
      JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'posted'
    ''');
    final expenses = await _sum(
      "SELECT COALESCE(SUM(amount_minor),0) FROM expenses",
    );
    final cash = await getCashBalanceByMethod('cash');
    final bank = await getCashBalanceByMethod('bank');
    final receivable = await _sum(
      "SELECT COALESCE(SUM(total_minor - paid_minor),0) - (SELECT COALESCE(SUM(credit_minor),0) FROM sale_returns) FROM sales WHERE status='posted'",
    );
    final payable = await _sum(
      "SELECT COALESCE(SUM(total_minor - paid_minor),0) - (SELECT COALESCE(SUM(credit_minor),0) FROM purchase_returns) FROM purchases WHERE status='posted'",
    );

    return CompanySummaryReport(
      totalSales: sales,
      totalPurchases: purchases,
      totalCogs: cogs,
      totalExpenses: expenses,
      netProfit: sales - cogs - expenses,
      cashBalance: cash,
      bankBalance: bank,
      totalReceivable: receivable,
      totalPayable: payable,
    );
  }

  Future<CompanySummaryReport> getSummary() => getCompanySummary();

  Future<int> getCashBalanceByMethod(String paymentMethod) async {
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';
    return _sum('''
      SELECT COALESCE(
        SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
        0
      )
      FROM cash_transactions
      WHERE payment_method = ?
    ''', [method]);
  }

  Future<List<CashLedgerRow>> getCashLedger({int? limit}) async {
    final db = await _db;
    final rows = await db.query(
      'cash_transactions',
      orderBy: 'id ASC',
      limit: limit,
    );
    var running = 0;
    return rows.map((r) {
      final amount = (r['amount_minor'] as int?) ?? 0;
      if (r['direction'] == 'in') {
        running += amount;
      } else {
        running -= amount;
      }
      return CashLedgerRow(
        id: (r['id'] as int?) ?? 0,
        direction: (r['direction'] as String?) ?? 'in',
        paymentMethod: (r['payment_method'] as String?) ?? 'cash',
        amountMinor: amount,
        saleId: r['sale_id'] as int?,
        purchaseId: r['purchase_id'] as int?,
        expenseId: r['expense_id'] as int?,
        description: r['description'] as String?,
        createdAt: r['created_at'] as String?,
        runningBalanceMinor: running,
      );
    }).toList();
  }

  Future<int> getCashBalance() async {
    final ledger = await getCashLedger();
    if (ledger.isEmpty) return 0;
    return ledger.last.runningBalanceMinor;
  }

  Future<List<Map<String, dynamic>>> getPostedSales({
    int limit = 200,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await _db;
    final where = <String>["status = 'posted'"];
    final args = <Object?>[];
    if (fromDate != null) {
      where.add('created_at >= ?');
      args.add(fromDate);
    }
    if (toDate != null) {
      where.add('created_at <= ?');
      args.add(toDate);
    }
    return db.query(
      'sales',
      where: where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getPostedPurchases({
    int limit = 200,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await _db;
    final where = <String>["status = 'posted'"];
    final args = <Object?>[];
    if (fromDate != null) {
      where.add('created_at >= ?');
      args.add(fromDate);
    }
    if (toDate != null) {
      where.add('created_at <= ?');
      args.add(toDate);
    }
    return db.query(
      'purchases',
      where: where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getPostedSaleItems({int limit = 500}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT si.*, s.invoice_number, s.status FROM sale_items si
      JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'posted' ORDER BY si.id DESC LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, dynamic>>> getPostedPurchaseItems({
    int limit = 500,
  }) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT pi.*, p.invoice_number, p.status FROM purchase_items pi
      JOIN purchases p ON p.id = pi.purchase_id
      WHERE p.status = 'posted' ORDER BY pi.id DESC LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, dynamic>>> getInventoryStock({int limit = 500}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT p.*, pg.name AS group_name, pg.code AS group_code
      FROM products p
      LEFT JOIN product_groups pg ON pg.id = p.group_id
      ORDER BY p.name ASC
      LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, dynamic>>> getExpenses({
    int limit = 200,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (fromDate != null) {
      where.add('created_at >= ?');
      args.add(fromDate);
    }
    if (toDate != null) {
      where.add('created_at <= ?');
      args.add(toDate);
    }
    return db.query(
      'expenses',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getInstallments({int limit = 200}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT
        s.id,
        s.invoice_number,
        s.party_type,
        s.party_id,
        s.total_minor,
        s.paid_minor,
        (s.total_minor - s.paid_minor) AS remaining_minor,
        s.created_at,
        COALESCE(c.name, sp.name, e.name, 'غير معروف') AS party_name
      FROM sales s
      LEFT JOIN customers c ON s.party_type = 'customer' AND c.id = s.party_id
      LEFT JOIN suppliers sp ON s.party_type = 'supplier' AND sp.id = s.party_id
      LEFT JOIN employees e ON s.party_type = 'employee' AND e.id = s.party_id
      WHERE s.status = 'posted' AND (s.total_minor - s.paid_minor) > 0
      ORDER BY s.id DESC
      LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, dynamic>>> getVouchers({
    String? voucherType,
    int limit = 200,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (voucherType != null) {
      where.add('v.voucher_type = ?');
      args.add(voucherType);
    }
    args.add(limit);
    return db.rawQuery('''
      SELECT
        v.*,
        COALESCE(c.name, sp.name, e.name, 'غير معروف') AS party_name
      FROM vouchers v
      LEFT JOIN customers c ON v.party_type = 'customer' AND c.id = v.party_id
      LEFT JOIN suppliers sp ON v.party_type = 'supplier' AND sp.id = v.party_id
      LEFT JOIN employees e ON v.party_type = 'employee' AND e.id = v.party_id
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY v.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<PartyBalance>> getPartyBalances(String partyType) async {
    final db = await _db;
    final table = partyType == 'supplier'
        ? 'suppliers'
        : partyType == 'employee'
            ? 'employees'
            : 'customers';

    final rows = await db.rawQuery('''
      SELECT
        p.id AS party_id,
        p.name AS party_name,
        p.opening_balance_minor
          + COALESCE(tx.tx_balance, 0) * (CASE WHEN ? = 'supplier' THEN -1 ELSE 1 END) AS balance_minor
      FROM $table p
      LEFT JOIN (
        SELECT party_id, SUM(balance_delta) AS tx_balance
        FROM (
          SELECT party_id, SUM(total_minor - paid_minor) AS balance_delta
          FROM sales
          WHERE status = 'posted' AND party_type = ? AND party_id IS NOT NULL
          GROUP BY party_id
          UNION ALL
          SELECT party_id, -SUM(total_minor - paid_minor) AS balance_delta
          FROM purchases
          WHERE status = 'posted' AND party_type = ? AND party_id IS NOT NULL
          GROUP BY party_id
          UNION ALL
          SELECT s.party_id, -r.credit_minor FROM sale_returns r
          JOIN sales s ON s.id = r.sale_id WHERE s.party_type = ?
          UNION ALL
          SELECT x.party_id, r.credit_minor FROM purchase_returns r
          JOIN purchases x ON x.id = r.purchase_id WHERE x.party_type = ?
          UNION ALL
          SELECT party_id, CASE voucher_type WHEN 'payment' THEN amount_minor ELSE -amount_minor END
          FROM vouchers WHERE sale_id IS NULL AND purchase_id IS NULL AND voided=0 AND party_type = ?
        )
        GROUP BY party_id
      ) tx ON tx.party_id = p.id
      WHERE p.active = 1
      ORDER BY p.name COLLATE NOCASE ASC
    ''', [partyType, partyType, partyType, partyType, partyType, partyType]);

    return rows
        .map(
          (r) => PartyBalance(
            partyType: partyType,
            partyId: (r['party_id'] as int?) ?? 0,
            partyName: (r['party_name'] as String?) ?? 'غير معروف',
            balanceMinor: (r['balance_minor'] as int?) ?? 0,
          ),
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> getPartyMovement(
    String partyType,
    int partyId,
  ) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT
        jl.id,
        jl.entry_id,
        je.reference,
        je.description,
        je.posted_at,
        a.code AS account_code,
        a.name AS account_name,
        jl.party_type,
        jl.party_id,
        jl.debit_minor,
        jl.credit_minor
      FROM journal_lines jl
      JOIN journal_entries je ON je.id = jl.entry_id
      JOIN accounts a ON a.id = jl.account_id
      WHERE jl.party_type = ? AND jl.party_id = ?
      ORDER BY je.posted_at ASC, jl.id ASC
    ''', [partyType, partyId]);
  }
}
