import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'chart_of_accounts.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const int schemaVersion = 3;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final path = join(await getDatabasesPath(), 'app.db');
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  // ================= CREATE - V3 =================

  Future<void> _onCreate(Database db, int version) async {
    // 1. شجرة الحسابات
    await db.execute('''
      CREATE TABLE accounts(
        id INTEGER PRIMARY KEY,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK(account_type IN('asset','liability','equity','income','expense'))
      )
    ''');

    // 2. الأطراف
    await db.execute('''
      CREATE TABLE customers(
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE suppliers(
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE employees(
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // 3. المنتجات
    await db.execute('''
      CREATE TABLE products(
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        sku TEXT,
        buy_price_minor INTEGER NOT NULL DEFAULT 0,
        sell_price_minor INTEGER NOT NULL DEFAULT 0,
        stock_milli INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // 4. المبيعات
    await db.execute('''
      CREATE TABLE sales(
        id INTEGER PRIMARY KEY,
        invoice_number TEXT NOT NULL UNIQUE,
        customer_id INTEGER REFERENCES customers(id),
        party_type TEXT,
        party_id INTEGER,
        payment_method TEXT NOT NULL,
        partial_payment_method TEXT,
        discount_minor INTEGER NOT NULL DEFAULT 0,
        paid_minor INTEGER NOT NULL DEFAULT 0,
        total_minor INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY,
        sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL REFERENCES products(id),
        description TEXT,
        qty_milli INTEGER NOT NULL,
        unit_price_minor INTEGER NOT NULL,
        line_total_minor INTEGER NOT NULL
      )
    ''');

    // 5. المشتريات
    await db.execute('''
      CREATE TABLE purchases(
        id INTEGER PRIMARY KEY,
        invoice_number TEXT NOT NULL UNIQUE,
        supplier_id INTEGER REFERENCES suppliers(id),
        party_type TEXT,
        party_id INTEGER,
        payment_method TEXT NOT NULL,
        partial_payment_method TEXT,
        discount_minor INTEGER NOT NULL DEFAULT 0,
        paid_minor INTEGER NOT NULL DEFAULT 0,
        total_minor INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY,
        purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL REFERENCES products(id),
        description TEXT,
        qty_milli INTEGER NOT NULL,
        unit_cost_minor INTEGER NOT NULL,
        line_total_minor INTEGER NOT NULL
      )
    ''');

    // 6. القيود المحاسبية
    await db.execute('''
      CREATE TABLE journal_entries(
        id INTEGER PRIMARY KEY,
        reference TEXT UNIQUE,
        description TEXT,
        posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // V3: أضفنا party_type و party_id هنا
    // عشان كشف حساب العميل / المورد يطلع من القيود مباشرة
    await db.execute('''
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
    ''');

    // 7. الفهارس
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_journal_lines_entry ON journal_lines(entry_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_journal_lines_account ON journal_lines(account_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_journal_lines_party ON journal_lines(party_type, party_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sales_party ON sales(party_type, party_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_purchases_party ON purchases(party_type, party_id)');

    // 8. ازرع شجرة الحسابات الأساسية
    await ChartOfAccounts.ensureDefaults(db);
  }

  // ================= UPGRADE =================

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // V1 -> V2: (حافظ على الكود القديم هنا إذا كان عندك)
    // إذا كان مشروعك بدأ من V2 مباشرة، اتركها فاضية

    // V2 -> V3: إضافة ربط القيد بالطرف لكشف الحساب
    if (oldVersion < 3) {
      await _migrateV2ToV3(db);
    }
  }

  Future<void> _migrateV2ToV3(Database db) async {
    // افحص هل العمود موجود قبل الإضافة، عشان ما يطيح لو سويت ترقية مرتين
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

  // ================= HELPERS =================

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
