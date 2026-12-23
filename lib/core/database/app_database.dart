import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'chart_of_accounts.dart';

class AppDatabase {
  AppDatabase._({Database? testDb}) : _testDb = testDb;

  static final AppDatabase instance = AppDatabase._();

  factory AppDatabase.forTesting(Database db) => AppDatabase._(testDb: db);

  static const String fileName = 'almuhasib_pro.db';
  static const int schemaVersion = 3;

  final Database? _testDb;
  Database? _db;

  Future<Database> get database async {
    final testDb = _testDb;
    if (testDb != null) return testDb;
    if (_db != null) return _db!;
    final path = join(await getDatabasesPath(), fileName);
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  static Future<AppDatabase> openInMemoryForTesting() async {
    final db = await openDatabase(
      inMemoryDatabasePath,
      version: schemaVersion,
      onCreate: (db, version) async {
        await AppDatabase._()._onCreate(db, version);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await AppDatabase._()._onUpgrade(db, oldVersion, newVersion);
      },
    );
    return AppDatabase.forTesting(db);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  Future<String> integrityCheck() async {
    final db = await database;
    final result = await db.rawQuery('PRAGMA integrity_check');
    return result.first.values.first.toString();
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  // ===== السكيما الكاملة - V2 الأصلية + V3 =====
  static const List<String> _schemaV2 = [
    // accounts
    '''
    CREATE TABLE accounts(
      id INTEGER PRIMARY KEY,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      account_type TEXT NOT NULL CHECK(account_type IN('asset','liability','equity','income','expense'))
    )
    ''',
    // parties
    '''
    CREATE TABLE customers(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1))
    )
    ''',
    '''
    CREATE TABLE suppliers(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1))
    )
    ''',
    '''
    CREATE TABLE employees(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1))
    )
    ''',
    // products
    '''
    CREATE TABLE products(
      id INTEGER PRIMARY KEY,
      sku TEXT UNIQUE, barcode TEXT UNIQUE,
      name TEXT NOT NULL CHECK(length(trim(name)) > 0),
      buy_price_minor INTEGER NOT NULL DEFAULT 0 CHECK(buy_price_minor >= 0),
      sell_price_minor INTEGER NOT NULL DEFAULT 0 CHECK(sell_price_minor >= 0),
      stock_milli INTEGER NOT NULL DEFAULT 0 CHECK(stock_milli >= 0),
      active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1))
    )
    ''',
    // sales - فيها status و subtotal و total و paid و CHECKs
    '''
    CREATE TABLE sales(
      id INTEGER PRIMARY KEY,
      invoice_number TEXT NOT NULL UNIQUE,
      customer_id INTEGER REFERENCES customers(id) ON DELETE RESTRICT,
      party_type TEXT NOT NULL DEFAULT 'customer' CHECK(party_type IN('customer','supplier','employee')),
      party_id INTEGER,
      payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','credit','bank')),
      status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),
      subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor >= 0),
      discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor >= 0),
      total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor >= 0),
      paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor >= 0),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      CHECK(total_minor = subtotal_minor - discount_minor),
      CHECK(paid_minor <= total_minor),
      CHECK(customer_id IS NOT NULL OR party_id IS NOT NULL OR paid_minor = total_minor)
    )
    ''',
    '''
    CREATE TABLE sale_items(
      id INTEGER PRIMARY KEY,
      sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE RESTRICT,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
      description TEXT NOT NULL,
      qty_milli INTEGER NOT NULL CHECK(qty_milli > 0),
      unit_price_minor INTEGER NOT NULL CHECK(unit_price_minor >= 0),
      cost_minor_snapshot INTEGER NOT NULL CHECK(cost_minor_snapshot >= 0),
      line_total_minor INTEGER NOT NULL CHECK(line_total_minor >= 0)
    )
    ''',
    // purchases - فيها status
    '''
    CREATE TABLE purchases(
      id INTEGER PRIMARY KEY,
      invoice_number TEXT NOT NULL UNIQUE,
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE RESTRICT,
      party_type TEXT NOT NULL DEFAULT 'supplier' CHECK(party_type IN('supplier','customer','employee')),
      party_id INTEGER,
      payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','credit','bank')),
      status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),
      subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor >= 0),
      discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor >= 0),
      total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor >= 0),
      paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor >= 0),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      CHECK(total_minor = subtotal_minor - discount_minor),
      CHECK(paid_minor <= total_minor),
      CHECK(supplier_id IS NOT NULL OR party_id IS NOT NULL OR paid_minor = total_minor)
    )
    ''',
    '''
    CREATE TABLE purchase_items(
      id INTEGER PRIMARY KEY,
      purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE RESTRICT,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
      description TEXT NOT NULL,
      qty_milli INTEGER NOT NULL CHECK(qty_milli > 0),
      unit_cost_minor INTEGER NOT NULL CHECK(unit_cost_minor >= 0),
      line_total_minor INTEGER NOT NULL CHECK(line_total_minor >= 0)
    )
    ''',
    // inventory_movements - كان محذوف في ملفي المختصر
    '''
    CREATE TABLE inventory_movements(
      id INTEGER PRIMARY KEY,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
      sale_item_id INTEGER REFERENCES sale_items(id) ON DELETE RESTRICT,
      purchase_item_id INTEGER REFERENCES purchase_items(id) ON DELETE RESTRICT,
      source TEXT NOT NULL CHECK(source IN('opening','sale','purchase','adjustment','return')),
      qty_delta_milli INTEGER NOT NULL CHECK(qty_delta_milli <> 0),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      CHECK(sale_item_id IS NULL OR purchase_item_id IS NULL)
    )
    ''',
    // expenses
    '''
    CREATE TABLE expenses(
      id INTEGER PRIMARY KEY,
      category TEXT NOT NULL, title TEXT NOT NULL,
      amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
    ''',
    // cash_transactions - كان محذوف كله، وهو سبب فشل التقارير
    '''
    CREATE TABLE cash_transactions(
      id INTEGER PRIMARY KEY,
      direction TEXT NOT NULL CHECK(direction IN('in','out')),
      payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','bank')),
      amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
      sale_id INTEGER REFERENCES sales(id) ON DELETE RESTRICT,
      purchase_id INTEGER REFERENCES purchases(id) ON DELETE RESTRICT,
      expense_id INTEGER REFERENCES expenses(id) ON DELETE RESTRICT,
      description TEXT,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      CHECK((sale_id IS NOT NULL) + (purchase_id IS NOT NULL) + (expense_id IS NOT NULL) <= 1)
    )
    ''',
    // journal
    '''
    CREATE TABLE journal_entries(
      id INTEGER PRIMARY KEY, reference TEXT UNIQUE, description TEXT,
      posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
    ''',
    // V3: journal_lines فيها party_type و party_id
    '''
    CREATE TABLE journal_lines(
      id INTEGER PRIMARY KEY,
      entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE RESTRICT,
      account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
      debit_minor INTEGER NOT NULL DEFAULT 0 CHECK(debit_minor >= 0),
      credit_minor INTEGER NOT NULL DEFAULT 0 CHECK(credit_minor >= 0),
      party_type TEXT CHECK(party_type IN('customer','supplier','employee')),
      party_id INTEGER,
      CHECK((debit_minor > 0 AND credit_minor = 0) OR (credit_minor > 0 AND debit_minor = 0))
    )
    ''',
  ];

  static const List<String> _indexesV2 = [
    'CREATE INDEX IF NOT EXISTS idx_sales_customer ON sales(customer_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_party ON sales(party_type,party_id)',
    'CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id)',
    'CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items(product_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON purchases(supplier_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchases_party ON purchases(party_type,party_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchase_items_purchase ON purchase_items(purchase_id)',
    'CREATE INDEX IF NOT EXISTS idx_inventory_product_date ON inventory_movements(product_id,created_at)',
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_entry ON journal_lines(entry_id)',
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_account ON journal_lines(account_id)',
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_party ON journal_lines(party_type, party_id)',
  ];

  Future<void> _onCreate(Database db, int version) async {
    for (final stmt in _schemaV2) {
      await db.execute(stmt);
    }
    for (final idx in _indexesV2) {
      await db.execute(idx);
    }
    await ChartOfAccounts.ensureDefaults(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // إذا كان عندك ترقية V1 -> V2 أصلية، رجعها هنا
      // لا أقدر أخمنها، لا تتركها فاضية إذا عندك V1 في الإنتاج
    }
    if (oldVersion < 3) {
      await _migrateV2ToV3(db);
    }
  }

  Future<void> _migrateV2ToV3(Database db) async {
    final cols = await db.rawQuery("PRAGMA table_info(journal_lines)");
    final colNames = cols.map((c) => c['name'] as String).toSet();
    if (!colNames.contains('party_type')) {
      await db.execute(
          "ALTER TABLE journal_lines ADD COLUMN party_type TEXT CHECK(party_type IN('customer','supplier','employee'))");
    }
    if (!colNames.contains('party_id')) {
      await db.execute("ALTER TABLE journal_lines ADD COLUMN party_id INTEGER");
    }
    await db.execute(
        "CREATE INDEX IF NOT EXISTS idx_journal_lines_party ON journal_lines(party_type, party_id)");
  }
}
