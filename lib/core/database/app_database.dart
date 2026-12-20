// Almuhasib Pro - SQLite database bootstrap, schema version 1.
// Place at lib/core/database/app_database.dart.
// Requires sqflite and path packages in pubspec.yaml.
// New installations only: existing SharedPreferences data is not migrated here.
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  AppDatabase.forTesting(Database database) : _database = database;

  static final AppDatabase instance = AppDatabase._();
  static const int schemaVersion = 1;
  static const String fileName = 'almuhasib_pro.db';
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;
    return _opening ??= _open().then((db) {
      _database = db;
      return db;
    }).whenComplete(() => _opening = null);
  }

  static Future<AppDatabase> openInMemoryForTesting() async {
    final db = await openDatabase(
      inMemoryDatabasePath,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final statement in _schemaV1) {
          batch.execute(statement);
        }
        await batch.commit(noResult: true);
      },
    );
    return AppDatabase.forTesting(db);
  }

  Future<Database> _open() async {
    final location = p.join(await getDatabasesPath(), fileName);
    return openDatabase(
      location,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        // sqflite calls onCreate within its version-change transaction.
        final batch = db.batch();
        for (final statement in _schemaV1) {
          batch.execute(statement);
        }
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, from, to) async {
        // Never delete or silently recreate user financial data.
        throw StateError('Missing database migration: $from -> $to');
      },
      onDowngrade: (db, from, to) async {
        throw StateError('Database downgrade is not supported: $from -> $to');
      },
    );
  }

  /// All invoice, stock, cash, and journal writes must use the provided txn.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction<T>(action);
  }

  /// Returns SQLite integrity status; 'ok' means no structural errors found.
  Future<String> integrityCheck() async {
    final db = await database;
    final result = await db.rawQuery('PRAGMA integrity_check');
    return result.first.values.first.toString();
  }

  Future<void> close() async {
    final opening = _opening;
    if (opening != null) await opening;
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) await db.close();
  }

  static const List<String> _schemaV1 = [
    r'''
CREATE TABLE products(id INTEGER PRIMARY KEY,sku TEXT UNIQUE,barcode TEXT UNIQUE,name TEXT NOT NULL CHECK(length(trim(name))>0),buy_price_minor INTEGER NOT NULL DEFAULT 0 CHECK(buy_price_minor>=0),sell_price_minor INTEGER NOT NULL DEFAULT 0 CHECK(sell_price_minor>=0),stock_milli INTEGER NOT NULL DEFAULT 0 CHECK(stock_milli>=0),active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))
''',
    r'''
CREATE TABLE customers(id INTEGER PRIMARY KEY,name TEXT NOT NULL,phone TEXT,active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))
''',
    r'''
CREATE TABLE suppliers(id INTEGER PRIMARY KEY,name TEXT NOT NULL,phone TEXT,active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))
''',
    r'''
CREATE TABLE sales(id INTEGER PRIMARY KEY,invoice_number TEXT NOT NULL UNIQUE,customer_id INTEGER REFERENCES customers(id) ON DELETE RESTRICT,status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor>=0),discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor>=0),total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor>=0),paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor>=0),created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,CHECK(total_minor=subtotal_minor-discount_minor),CHECK(paid_minor<=total_minor),CHECK(customer_id IS NOT NULL OR paid_minor=total_minor))
''',
    r'''
CREATE TABLE sale_items(id INTEGER PRIMARY KEY,sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE RESTRICT,product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,description TEXT NOT NULL,qty_milli INTEGER NOT NULL CHECK(qty_milli>0),unit_price_minor INTEGER NOT NULL CHECK(unit_price_minor>=0),cost_minor_snapshot INTEGER NOT NULL CHECK(cost_minor_snapshot>=0),line_total_minor INTEGER NOT NULL CHECK(line_total_minor>=0))
''',
    r'''
CREATE TABLE purchases(id INTEGER PRIMARY KEY,invoice_number TEXT NOT NULL UNIQUE,supplier_id INTEGER REFERENCES suppliers(id) ON DELETE RESTRICT,status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor>=0),discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor>=0),total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor>=0),paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor>=0),created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,CHECK(total_minor=subtotal_minor-discount_minor),CHECK(paid_minor<=total_minor),CHECK(supplier_id IS NOT NULL OR paid_minor=total_minor))
''',
    r'''
CREATE TABLE purchase_items(id INTEGER PRIMARY KEY,purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE RESTRICT,product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,description TEXT NOT NULL,qty_milli INTEGER NOT NULL CHECK(qty_milli>0),unit_cost_minor INTEGER NOT NULL CHECK(unit_cost_minor>=0),line_total_minor INTEGER NOT NULL CHECK(line_total_minor>=0))
''',
    r'''
CREATE TABLE inventory_movements(id INTEGER PRIMARY KEY,product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,sale_item_id INTEGER REFERENCES sale_items(id) ON DELETE RESTRICT,purchase_item_id INTEGER REFERENCES purchase_items(id) ON DELETE RESTRICT,source TEXT NOT NULL CHECK(source IN('opening','sale','purchase','adjustment','return')),qty_delta_milli INTEGER NOT NULL CHECK(qty_delta_milli<>0),created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,CHECK(sale_item_id IS NULL OR purchase_item_id IS NULL))
''',
    r'''
CREATE TABLE expenses(id INTEGER PRIMARY KEY,category TEXT NOT NULL,title TEXT NOT NULL,amount_minor INTEGER NOT NULL CHECK(amount_minor>0),created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)
''',
    r'''
CREATE TABLE cash_transactions(id INTEGER PRIMARY KEY,direction TEXT NOT NULL CHECK(direction IN('in','out')),amount_minor INTEGER NOT NULL CHECK(amount_minor>0),sale_id INTEGER REFERENCES sales(id) ON DELETE RESTRICT,purchase_id INTEGER REFERENCES purchases(id) ON DELETE RESTRICT,expense_id INTEGER REFERENCES expenses(id) ON DELETE RESTRICT,description TEXT,created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,CHECK((sale_id IS NOT NULL)+(purchase_id IS NOT NULL)+(expense_id IS NOT NULL)<=1))
''',
    r'''
CREATE TABLE accounts(id INTEGER PRIMARY KEY,code TEXT NOT NULL UNIQUE,name TEXT NOT NULL,account_type TEXT NOT NULL CHECK(account_type IN('asset','liability','equity','income','expense')))
''',
    r'''
CREATE TABLE journal_entries(id INTEGER PRIMARY KEY,reference TEXT UNIQUE,description TEXT,posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)
''',
    r'''
CREATE TABLE journal_lines(id INTEGER PRIMARY KEY,entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE RESTRICT,account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,debit_minor INTEGER NOT NULL DEFAULT 0 CHECK(debit_minor>=0),credit_minor INTEGER NOT NULL DEFAULT 0 CHECK(credit_minor>=0),CHECK((debit_minor>0 AND credit_minor=0) OR (credit_minor>0 AND debit_minor=0)))
''',
    r'''
CREATE INDEX idx_sales_customer ON sales(customer_id)
''',
    r'''
CREATE INDEX idx_sale_items_sale ON sale_items(sale_id)
''',
    r'''
CREATE INDEX idx_sale_items_product ON sale_items(product_id)
''',
    r'''
CREATE INDEX idx_purchases_supplier ON purchases(supplier_id)
''',
    r'''
CREATE INDEX idx_purchase_items_purchase ON purchase_items(purchase_id)
''',
    r'''
CREATE INDEX idx_inventory_product_date ON inventory_movements(product_id,created_at)
''',
    r'''
CREATE INDEX idx_journal_lines_entry ON journal_lines(entry_id)
''',
    r'''
CREATE INDEX idx_journal_lines_account ON journal_lines(account_id)
''',
  ];
}
