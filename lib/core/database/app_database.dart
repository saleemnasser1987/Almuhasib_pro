import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'chart_of_accounts.dart';

class AppDatabase {
  AppDatabase._({Database? testDb}) : _testDb = testDb;

  static final AppDatabase instance = AppDatabase._();

  // للاختبارات
  factory AppDatabase.forTesting(Database db) => AppDatabase._(testDb: db);

  static const String fileName = 'almuhasib_pro.db';
  static const int schemaVersion = 3;

  final Database? _testDb;
  Database? _db;

  Future<Database> get database async {
    final testDb = _testDb;
    if (testDb != null) return testDb; // بدون ! عشان ما يطلع warning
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

  // مهم: ترجع AppDatabase مو Database، عشان الاختبارات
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

  // مهم: ترجع String مو List، عشان الاختبار يسوي .toLowerCase()
  Future<String> integrityCheck() async {
    final db = await database;
    final result = await db.rawQuery('PRAGMA integrity_check');
    return result.first.values.first.toString();
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static const List<String> _schemaV2 = [
    '''
    CREATE TABLE accounts(
      id INTEGER PRIMARY KEY,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      account_type TEXT NOT NULL CHECK(account_type IN('asset','liability','equity','income','expense'))
    )
    ''',
    '''
    CREATE TABLE customers(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE suppliers(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE employees(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      active INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE products(
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, sku TEXT,
      buy_price_minor INTEGER NOT NULL DEFAULT 0,
      sell_price_minor INTEGER NOT NULL DEFAULT 0,
      stock_milli INTEGER NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE sales(
      id INTEGER PRIMARY KEY, invoice_number TEXT NOT NULL UNIQUE,
      customer_id INTEGER REFERENCES customers(id),
      party_type TEXT, party_id INTEGER, payment_method TEXT NOT NULL,
      partial_payment_method TEXT, discount_minor INTEGER NOT NULL DEFAULT 0,
      paid_minor INTEGER NOT NULL DEFAULT 0, total_minor INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
    ''',
    '''
    CREATE TABLE sale_items(
      id INTEGER PRIMARY KEY, sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
      product_id INTEGER NOT NULL REFERENCES products(id), description TEXT,
      qty_milli INTEGER NOT NULL, unit_price_minor INTEGER NOT NULL,
      line_total_minor INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE purchases(
      id INTEGER PRIMARY KEY, invoice_number TEXT NOT NULL UNIQUE,
      supplier_id INTEGER REFERENCES suppliers(id),
      party_type TEXT, party_id INTEGER, payment_method TEXT NOT NULL,
      partial_payment_method TEXT, discount_minor INTEGER NOT NULL DEFAULT 0,
      paid_minor INTEGER NOT NULL DEFAULT 0, total_minor INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
    ''',
    '''
    CREATE TABLE purchase_items(
      id INTEGER PRIMARY KEY, purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
      product_id INTEGER NOT NULL REFERENCES products(id), description TEXT,
      qty_milli INTEGER NOT NULL, unit_cost_minor INTEGER NOT NULL,
      line_total_minor INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE journal_entries(
      id INTEGER PRIMARY KEY, reference TEXT UNIQUE, description TEXT,
      posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
    ''',
    // V3: أضفنا party_type و party_id
    '''
    CREATE TABLE journal_lines(
      id INTEGER PRIMARY KEY,
      entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
      account_id INTEGER NOT NULL REFERENCES accounts(id),
      debit_minor INTEGER NOT NULL DEFAULT 0 CHECK(debit_minor >= 0),
      credit_minor INTEGER NOT NULL DEFAULT 0 CHECK(credit_minor >= 0),
      party_type TEXT CHECK(party_type IN('customer','supplier','employee')),
      party_id INTEGER,
      CHECK(debit_minor = 0 OR credit_minor = 0)
    )
    ''',
  ];

  static const List<String> _indexesV2 = [
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_entry ON journal_lines(entry_id)',
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_account ON journal_lines(account_id)',
    'CREATE INDEX IF NOT EXISTS idx_journal_lines_party ON journal_lines(party_type, party_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_party ON sales(party_type, party_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchases_party ON purchases(party_type, party_id)',
  ];

  Future<void> _onCreate(Database db, int version) async {
    for (final stmt in _schemaV2) {
      await db.execute(stmt);
    }
    for (final idx in _indexesV2) {
      await db.execute(idx);
    }
    await ChartOfAccounts.ensureDefaults(db as Transaction);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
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
