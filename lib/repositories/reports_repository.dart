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
  final int totalExpenses;
  final int cashBalance;
  final int totalReceivable;
  final int totalPayable;
  const CompanySummaryReport({
    required this.totalSales,
    required this.totalPurchases,
    required this.totalExpenses,
    required this.cashBalance,
    required this.totalReceivable,
    required this.totalPayable,
  });
}

class PartyBalance {
  final String partyType;
  final int partyId;
  final String partyName;
  final int balanceMinor; // + يعني له علينا / علينا له حسب النوع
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
    if (_database != null) return _database!;
    if (_appDb != null) return _appDb!.database;
    return AppDatabase.instance.database;
  }

  Future<int> _sum(String sql) async {
    final db = await _db;
    final r = await db.rawQuery(sql);
    return (r.first.values.first as int?) ?? 0;
  }

  // اللي تناديه الاختبارات
  Future<CompanySummaryReport> getCompanySummary() async {
    final sales = await _sum(
        "SELECT COALESCE(SUM(total_minor),0) FROM sales WHERE status='posted'");
    final purchases = await _sum(
        "SELECT COALESCE(SUM(total_minor),0) FROM purchases WHERE status='posted'");
    final expenses = await _sum(
        "SELECT COALESCE(SUM(amount_minor),0) FROM expenses");
    final cash = await getCashBalance();
    final receivable = await _sum(
        "SELECT COALESCE(SUM(total_minor - paid_minor),0) FROM sales WHERE status='posted'");
    final payable = await _sum(
        "SELECT COALESCE(SUM(total_minor - paid_minor),0) FROM purchases WHERE status='posted'");
    return CompanySummaryReport(
      totalSales: sales,
      totalPurchases: purchases,
      totalExpenses: expenses,
      cashBalance: cash,
      totalReceivable: receivable,
      totalPayable: payable,
    );
  }

  // الاسم القديم - خليه alias عشان ما يكسر شي
  Future<CompanySummaryReport> getSummary() => getCompanySummary();

  Future<List<CashLedgerRow>> getCashLedger() async {
    final db = await _db;
    final rows = await db.query('cash_transactions', orderBy: 'id ASC');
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

  Future<List<Map<String, dynamic>>> getPostedSales() async {
    final db = await _db;
    return db.query('sales', where: "status='posted'", orderBy: 'id DESC');
  }

  Future<List<Map<String, dynamic>>> getPostedPurchases() async {
    final db = await _db;
    return db.query('purchases',
        where: "status='posted'", orderBy: 'id DESC');
  }

  Future<List<Map<String, dynamic>>> getPostedSaleItems() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT si.*, s.invoice_number, s.status FROM sale_items si
      JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'posted' ORDER BY si.id DESC
    ''');
  }

  Future<List<Map<String, dynamic>>> getPostedPurchaseItems() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT pi.*, p.invoice_number, p.status FROM purchase_items pi
      JOIN purchases p ON p.id = pi.purchase_id
      WHERE p.status = 'posted' ORDER BY pi.id DESC
    ''');
  }

  Future<List<Map<String, dynamic>>> getInventoryStock() async {
    final db = await _db;
    return db.query('products', orderBy: 'name ASC');
  }

  Future<List<Map<String, dynamic>>> getExpenses() async {
    final db = await _db;
    return db.query('expenses', orderBy: 'id DESC');
  }

  Future<List<PartyBalance>> getPartyBalances(String partyType) async {
    final db = await _db;
    // partyType: customer | supplier | employee
    // الرصيد = مجموع الفواتير - المدفوع، من القيود
    final table = partyType == 'supplier' ? 'purchases' : 'sales';
    final rows = await db.rawQuery('''
      SELECT party_id, COALESCE(SUM(total_minor - paid_minor),0) AS balance
      FROM $table WHERE status='posted' AND party_id IS NOT NULL
      GROUP BY party_id
    ''');
    final out = <PartyBalance>[];
    for (final r in rows) {
      final id = (r['party_id'] as int?) ?? 0;
      final nameTable = partyType == 'supplier'
          ? 'suppliers'
          : partyType == 'employee'
              ? 'employees'
              : 'customers';
      final nameRows = await db.query(nameTable,
          columns: ['name'], where: 'id = ?', whereArgs: [id], limit: 1);
      out.add(PartyBalance(
        partyType: partyType,
        partyId: id,
        partyName:
            nameRows.isEmpty ? 'غير معروف' : (nameRows.first['name'] as String? ?? ''),
        balanceMinor: (r['balance'] as int?) ?? 0,
      ));
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> getPartyMovement(
      String partyType, int partyId) async {
    final db = await _db;
    return db.query('journal_lines',
        where: 'party_type = ? AND party_id = ?',
        whereArgs: [partyType, partyId],
        orderBy: 'id ASC');
  }
}
