import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  AppDatabase.forTesting(Database database) : _database = database;

  static final AppDatabase instance = AppDatabase._();
  static const int schemaVersion = 14;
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
        await _createSchema(db, version);
      },
      onUpgrade: (db, from, to) async {
        await _upgradeSchema(db, from, to);
      },
      onDowngrade: (db, from, to) async {
        throw StateError('Database downgrade is not supported: $from -> $to');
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
        await _createSchema(db, version);
      },
      onUpgrade: (db, from, to) async {
        await _upgradeSchema(db, from, to);
      },
      onDowngrade: (db, from, to) async {
        throw StateError('Database downgrade is not supported: $from -> $to');
      },
    );
  }

  static Future<void> _createSchema(Database db, int version) async {
    if (version != schemaVersion) {
      throw StateError('Unsupported schema version: $version');
    }
    final batch = db.batch();
    for (final statement in _schemaV1) {
      batch.execute(statement);
    }
    await batch.commit(noResult: true);

    if (version >= 2) {
      await _migrateV1ToV2(db);
    }
    if (version >= 3) {
      await _migrateV2ToV3(db);
    }
    if (version >= 4) {
      await _migrateV3ToV4(db);
    }
    if (version >= 5) {
      await _migrateV4ToV5(db);
    }
    if (version >= 6) {
      await _migrateV5ToV6(db);
    }
    if (version >= 7) {
      await _migrateV6ToV7(db);
    }
    if (version >= 8) {
      await _migrateV7ToV8(db);
    }
    if (version >= 9) {
      await _migrateV8ToV9(db);
    }
    if (version >= 10) {
      await _migrateV9ToV10(db);
    }
    if (version >= 11) {
      await _migrateV10ToV11(db);
    }
    if (version >= 12) {
      await _migrateV11ToV12(db);
    }
    if (version >= 13) {
      await _migrateV12ToV13(db);
    }
    if (version >= 14) {
      await _migrateV13ToV14(db);
    }
  }

  static Future<void> _upgradeSchema(Database db, int from, int to) async {
    if (from < 1 || to > schemaVersion || from >= to) {
      throw StateError('Database upgrade is not supported: $from -> $to');
    }
    if (from < 2 && to >= 2) {
      await _migrateV1ToV2(db);
    }
    if (from < 3 && to >= 3) {
      await _migrateV2ToV3(db);
    }
    if (from < 4 && to >= 4) {
      await _migrateV3ToV4(db);
    }
    if (from < 5 && to >= 5) {
      await _migrateV4ToV5(db);
    }
    if (from < 6 && to >= 6) {
      await _migrateV5ToV6(db);
    }
    if (from < 7 && to >= 7) {
      await _migrateV6ToV7(db);
    }
    if (from < 8 && to >= 8) {
      await _migrateV7ToV8(db);
    }
    if (from < 9 && to >= 9) {
      await _migrateV8ToV9(db);
    }
    if (from < 10 && to >= 10) {
      await _migrateV9ToV10(db);
    }
    if (from < 11 && to >= 11) {
      await _migrateV10ToV11(db);
    }
    if (from < 12 && to >= 12) {
      await _migrateV11ToV12(db);
    }
    if (from < 13 && to >= 13) {
      await _migrateV12ToV13(db);
    }
    if (from < 14 && to >= 14) {
      await _migrateV13ToV14(db);
    }
  }

  static Future<void> _migrateV5ToV6(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sale_returns(
        id INTEGER PRIMARY KEY,
        sale_id INTEGER NOT NULL REFERENCES sales(id),
        sale_item_id INTEGER NOT NULL REFERENCES sale_items(id),
        qty_milli INTEGER NOT NULL CHECK(qty_milli>0),
        amount_minor INTEGER NOT NULL,
        cost_minor INTEGER NOT NULL,
        credit_minor INTEGER NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
  }

  static Future<void> _migrateV6ToV7(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_returns(
        id INTEGER PRIMARY KEY,
        purchase_id INTEGER NOT NULL REFERENCES purchases(id),
        purchase_item_id INTEGER NOT NULL REFERENCES purchase_items(id),
        qty_milli INTEGER NOT NULL CHECK(qty_milli>0),
        amount_minor INTEGER NOT NULL,
        credit_minor INTEGER NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
  }

  static Future<void> _migrateV7ToV8(Database db) async {
    if (!await _hasColumn(db, 'products', 'min_stock_milli')) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN min_stock_milli INTEGER NOT NULL DEFAULT 5000',
      );
    }
  }

  static Future<void> _migrateV8ToV9(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS manual_journal_entries(
        id INTEGER PRIMARY KEY,
        account_key TEXT NOT NULL,
        account_name TEXT,
        account_group TEXT,
        entry_type TEXT,
        amount_minor INTEGER NOT NULL DEFAULT 0,
        delta_minor INTEGER NOT NULL DEFAULT 0,
        description TEXT,
        entry_date TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
  }

  static Future<void> _migrateV9ToV10(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS repair_tickets(
        id INTEGER PRIMARY KEY, ticket_code TEXT, customer_name TEXT NOT NULL,
        phone TEXT, device TEXT NOT NULL, service_type TEXT, issue TEXT,
        part_id INTEGER, part_name TEXT,
        total_minor INTEGER NOT NULL DEFAULT 0, paid_minor INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL, due_date TEXT, created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_repairs(
        id INTEGER PRIMARY KEY, device TEXT NOT NULL, qty INTEGER NOT NULL DEFAULT 1,
        cost_minor INTEGER NOT NULL DEFAULT 0, notes TEXT, status TEXT NOT NULL,
        created_at TEXT
      )
    ''');
  }

  static Future<void> _migrateV10ToV11(Database db) async {
    if (!await _hasColumn(db, 'inventory_movements', 'note')) {
      await db.execute('ALTER TABLE inventory_movements ADD COLUMN note TEXT');
    }
  }

  static Future<void> _migrateV11ToV12(Database db) async {
    // القيود اليدوية على الصناديق والبنوك تُرحَّل إلى نفس دفتر اليومية
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS manual_post AFTER INSERT ON manual_journal_entries
WHEN NEW.delta_minor<>0 AND NEW.account_key LIKE 'custom:%'
  AND EXISTS(SELECT 1 FROM accounts WHERE id=CAST(substr(NEW.account_key,8) AS INTEGER) AND (code LIKE 'BANK-%' OR code LIKE 'CASH-%' OR code LIKE 'WALLET-%' OR code LIKE 'PETTY%' OR code IN ('1010','1015','1020')))
BEGIN
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('3010','رأس المال / جاري المالك','equity');
  INSERT INTO journal_entries(reference,description) VALUES('MAN-'||NEW.id,COALESCE(NEW.description,'قيد يدوي'));
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor)
    VALUES((SELECT id FROM journal_entries WHERE reference='MAN-'||NEW.id),CAST(substr(NEW.account_key,8) AS INTEGER),MAX(NEW.delta_minor,0),MAX(-NEW.delta_minor,0));
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor)
    VALUES((SELECT id FROM journal_entries WHERE reference='MAN-'||NEW.id),(SELECT id FROM accounts WHERE code='3010'),MAX(-NEW.delta_minor,0),MAX(NEW.delta_minor,0));
  INSERT INTO cash_transactions(direction,payment_method,amount_minor,account_id,description)
    VALUES(CASE WHEN NEW.delta_minor>0 THEN 'in' ELSE 'out' END,
      CASE WHEN (SELECT code FROM accounts WHERE id=CAST(substr(NEW.account_key,8) AS INTEGER)) LIKE 'BANK-%' THEN 'bank' ELSE 'cash' END,
      ABS(NEW.delta_minor),CAST(substr(NEW.account_key,8) AS INTEGER),'MAN-'||NEW.id||': '||COALESCE(NEW.description,''));
END
''');
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS manual_unpost AFTER DELETE ON manual_journal_entries
BEGIN
  DELETE FROM journal_lines WHERE entry_id IN (SELECT id FROM journal_entries WHERE reference='MAN-'||OLD.id);
  DELETE FROM journal_entries WHERE reference='MAN-'||OLD.id;
  DELETE FROM cash_transactions WHERE description LIKE 'MAN-'||OLD.id||': %';
END
''');
    final old = await db.query('manual_journal_entries');
    for (final row in old) {
      await db.delete('manual_journal_entries', where: 'id = ?', whereArgs: [row['id']]);
      await db.insert('manual_journal_entries', row);
    }
  }

  static Future<void> _migrateV12ToV13(Database db) async {
    if (!await _hasColumn(db, 'vouchers', 'voided')) {
      await db.execute('ALTER TABLE vouchers ADD COLUMN voided INTEGER NOT NULL DEFAULT 0');
    }
  }

  static Future<void> _migrateV13ToV14(Database db) async {
    if (!await _hasColumn(db, 'repair_tickets', 'paid_account_id')) {
      await db.execute('ALTER TABLE repair_tickets ADD COLUMN paid_account_id INTEGER');
    }
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS repair_paid_new AFTER INSERT ON repair_tickets WHEN NEW.paid_minor>0
BEGIN
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('1010','صندوق اليومية','asset');
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('4350','إيرادات الصيانة','income');
  INSERT INTO journal_entries(reference,description) VALUES('REP-'||NEW.id||'-'||NEW.paid_minor,'تحصيل صيانة: '||NEW.customer_name);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REP-'||NEW.id||'-'||NEW.paid_minor),COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010')),NEW.paid_minor,0);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REP-'||NEW.id||'-'||NEW.paid_minor),(SELECT id FROM accounts WHERE code='4350'),0,NEW.paid_minor);
  INSERT INTO cash_transactions(direction,payment_method,amount_minor,account_id,description)
    VALUES('in',CASE WHEN (SELECT code FROM accounts WHERE id=COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010'))) LIKE 'BANK-%' THEN 'bank' ELSE 'cash' END,
      NEW.paid_minor,COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010')),'تحصيل صيانة: '||NEW.customer_name);
END
''');
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS repair_paid_more AFTER UPDATE OF paid_minor ON repair_tickets WHEN NEW.paid_minor>OLD.paid_minor
BEGIN
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('1010','صندوق اليومية','asset');
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('4350','إيرادات الصيانة','income');
  INSERT INTO journal_entries(reference,description) VALUES('REP-'||NEW.id||'-'||NEW.paid_minor,'تحصيل صيانة: '||NEW.customer_name);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REP-'||NEW.id||'-'||NEW.paid_minor),COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010')),NEW.paid_minor-OLD.paid_minor,0);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REP-'||NEW.id||'-'||NEW.paid_minor),(SELECT id FROM accounts WHERE code='4350'),0,NEW.paid_minor-OLD.paid_minor);
  INSERT INTO cash_transactions(direction,payment_method,amount_minor,account_id,description)
    VALUES('in',CASE WHEN (SELECT code FROM accounts WHERE id=COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010'))) LIKE 'BANK-%' THEN 'bank' ELSE 'cash' END,
      NEW.paid_minor-OLD.paid_minor,COALESCE(NEW.paid_account_id,(SELECT id FROM accounts WHERE code='1010')),'تحصيل صيانة: '||NEW.customer_name);
END
''');
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS repair_part_cost AFTER INSERT ON repair_tickets
WHEN NEW.part_id IS NOT NULL AND (SELECT avg_cost_minor FROM products WHERE id=NEW.part_id)>0
BEGIN
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('5010','تكلفة البضاعة المباعة','expense');
  INSERT OR IGNORE INTO accounts(code,name,account_type) VALUES('1200','المخزون','asset');
  INSERT INTO journal_entries(reference,description) VALUES('REPPART-'||NEW.id,'قطعة صيانة: '||NEW.customer_name);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REPPART-'||NEW.id),(SELECT id FROM accounts WHERE code='5010'),(SELECT avg_cost_minor FROM products WHERE id=NEW.part_id),0);
  INSERT INTO journal_lines(entry_id,account_id,debit_minor,credit_minor) VALUES((SELECT id FROM journal_entries WHERE reference='REPPART-'||NEW.id),(SELECT id FROM accounts WHERE code='1200'),0,(SELECT avg_cost_minor FROM products WHERE id=NEW.part_id));
END
''');
  }

  static Future<bool> _hasColumn(Database db, String table, String column) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.any((r) => r['name'] == column);
  }

  static Future<void> _migrateV1ToV2(Database db) async {
    if (!await _hasColumn(db, 'products', 'sell_price_2_minor')) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN sell_price_2_minor INTEGER NOT NULL DEFAULT 0 CHECK(sell_price_2_minor>=0)',
      );
    }
    if (!await _hasColumn(db, 'products', 'sell_price_3_minor')) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN sell_price_3_minor INTEGER NOT NULL DEFAULT 0 CHECK(sell_price_3_minor>=0)',
      );
    }
    if (!await _hasColumn(db, 'products', 'notes')) {
      await db.execute('ALTER TABLE products ADD COLUMN notes TEXT');
    }
    if (!await _hasColumn(db, 'products', 'image_path')) {
      await db.execute('ALTER TABLE products ADD COLUMN image_path TEXT');
    }
    if (!await _hasColumn(db, 'products', 'is_service')) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN is_service INTEGER NOT NULL DEFAULT 0 CHECK(is_service IN(0,1))',
      );
    }
  }

  static Future<void> _migrateV2ToV3(Database db) async {
    if (!await _hasColumn(db, 'sales', 'account_id')) {
      await db.execute(
        'ALTER TABLE sales ADD COLUMN account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT',
      );
    }
    if (!await _hasColumn(db, 'purchases', 'account_id')) {
      await db.execute(
        'ALTER TABLE purchases ADD COLUMN account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT',
      );
    }
    if (!await _hasColumn(db, 'cash_transactions', 'account_id')) {
      await db.execute(
        'ALTER TABLE cash_transactions ADD COLUMN account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT',
      );
    }
    if (!await _hasColumn(db, 'vouchers', 'account_id')) {
      await db.execute(
        'ALTER TABLE vouchers ADD COLUMN account_id INTEGER REFERENCES accounts(id) ON DELETE RESTRICT',
      );
    }

    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_account ON sales(account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchases_account ON purchases(account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cash_account ON cash_transactions(account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vouchers_account ON vouchers(account_id)');
  }

  static Future<void> _migrateV3ToV4(Database db) async {
    if (!await _hasColumn(db, 'products', 'category')) {
      await db.execute('ALTER TABLE products ADD COLUMN category TEXT');
    }
    if (!await _hasColumn(db, 'products', 'wholesale_price_minor')) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN wholesale_price_minor INTEGER NOT NULL DEFAULT 0',
      );
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS scrap_phones(
        id INTEGER PRIMARY KEY,
        device TEXT NOT NULL,
        seller TEXT,
        seller_phone TEXT,
        cost_minor INTEGER NOT NULL DEFAULT 0,
        parts_desc TEXT,
        status TEXT NOT NULL DEFAULT 'بانتظار التفكيك',
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS scrap_parts(
        id INTEGER PRIMARY KEY,
        scrap_id INTEGER NOT NULL REFERENCES scrap_phones(id) ON DELETE CASCADE,
        part_name TEXT NOT NULL,
        qty INTEGER NOT NULL DEFAULT 1,
        cost_minor INTEGER NOT NULL DEFAULT 0,
        product_id INTEGER REFERENCES products(id) ON DELETE SET NULL
      )
    ''');
  }

  static Future<void> _migrateV4ToV5(Database db) async {
    // Keep journal_entries intact for double-entry accounting (reference, description, posted_at)
    // and store manual ledger / cash entries in daily_journal_entries.
    final tableInfo = await db.rawQuery("PRAGMA table_info(journal_entries)");
    final hasReference = tableInfo.any((r) => r['name'] == 'reference');
    final hasAccountKey = tableInfo.any((r) => r['name'] == 'account_key');

    if (tableInfo.isNotEmpty && !hasReference && hasAccountKey) {
      await db.execute('ALTER TABLE journal_entries RENAME TO daily_journal_entries_migrated');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS journal_entries(
          id INTEGER PRIMARY KEY,
          reference TEXT UNIQUE,
          description TEXT,
          posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
      ''');
    }

    await db.execute('''
      CREATE TABLE IF NOT EXISTS daily_journal_entries(
        id INTEGER PRIMARY KEY,
        account_key TEXT NOT NULL,
        account_name TEXT NOT NULL,
        account_group TEXT NOT NULL DEFAULT '',
        entry_type TEXT NOT NULL DEFAULT 'in',
        amount_minor INTEGER NOT NULL DEFAULT 0,
        delta_minor INTEGER NOT NULL DEFAULT 0,
        description TEXT NOT NULL,
        entry_date TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_daily_journal_key ON daily_journal_entries(account_key)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_daily_journal_date ON daily_journal_entries(entry_date)',
    );

    final legacyExists = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='daily_journal_entries_migrated'",
    );
    if (legacyExists.isNotEmpty) {
      await db.execute('''
        INSERT INTO daily_journal_entries(
          id, account_key, account_name, account_group, entry_type,
          amount_minor, delta_minor, description, entry_date
        )
        SELECT
          id, account_key, account_name, account_group, entry_type,
          amount_minor, delta_minor, description, entry_date
        FROM daily_journal_entries_migrated
      ''');
      await db.execute('DROP TABLE daily_journal_entries_migrated');
    }
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction<T>(action);
  }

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
    'CREATE TABLE product_groups('
        'id INTEGER PRIMARY KEY,'
        'code TEXT NOT NULL UNIQUE CHECK(length(trim(code))>0),'
        'name TEXT NOT NULL UNIQUE CHECK(length(trim(name))>0),'
        'next_item_seq INTEGER NOT NULL DEFAULT 0 CHECK(next_item_seq>=0),'
        'active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))',
    'CREATE TABLE products('
        'id INTEGER PRIMARY KEY,'
        'group_id INTEGER REFERENCES product_groups(id) ON DELETE RESTRICT,'
        'sku TEXT UNIQUE,'
        'barcode TEXT UNIQUE,'
        'name TEXT NOT NULL CHECK(length(trim(name))>0),'
        'last_cost_minor INTEGER NOT NULL DEFAULT 0 CHECK(last_cost_minor>=0),'
        'avg_cost_minor INTEGER NOT NULL DEFAULT 0 CHECK(avg_cost_minor>=0),'
        'sell_price_minor INTEGER NOT NULL DEFAULT 0 CHECK(sell_price_minor>=0),'
        'stock_milli INTEGER NOT NULL DEFAULT 0 CHECK(stock_milli>=0),'
        'active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))',
    'CREATE TABLE customers('
        'id INTEGER PRIMARY KEY,'
        'name TEXT NOT NULL CHECK(length(trim(name))>0),'
        'phone TEXT UNIQUE,'
        'address TEXT,'
        'opening_balance_minor INTEGER NOT NULL DEFAULT 0,'
        'active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))',
    'CREATE TABLE suppliers('
        'id INTEGER PRIMARY KEY,'
        'name TEXT NOT NULL CHECK(length(trim(name))>0),'
        'phone TEXT UNIQUE,'
        'address TEXT,'
        'opening_balance_minor INTEGER NOT NULL DEFAULT 0,'
        'active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))',
    'CREATE TABLE employees('
        'id INTEGER PRIMARY KEY,'
        'name TEXT NOT NULL CHECK(length(trim(name))>0),'
        'phone TEXT UNIQUE,'
        'address TEXT,'
        'opening_balance_minor INTEGER NOT NULL DEFAULT 0,'
        'active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))',
    "CREATE TABLE sales("
        "id INTEGER PRIMARY KEY,"
        "invoice_number TEXT NOT NULL UNIQUE,"
        "party_type TEXT NOT NULL DEFAULT 'customer' CHECK(party_type IN('customer','supplier','employee')),"
        "party_id INTEGER,"
        "payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','credit','bank')),"
        "status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),"
        "subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor>=0),"
        "discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor>=0),"
        "total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor>=0),"
        "paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor>=0),"
        "created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        "CHECK(total_minor=subtotal_minor-discount_minor),"
        "CHECK(paid_minor<=total_minor),"
        "CHECK(party_id IS NOT NULL OR paid_minor=total_minor))",
    'CREATE TABLE sale_items('
        'id INTEGER PRIMARY KEY,'
        'sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE RESTRICT,'
        'product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,'
        'description TEXT NOT NULL,'
        'qty_milli INTEGER NOT NULL CHECK(qty_milli>0),'
        'unit_price_minor INTEGER NOT NULL CHECK(unit_price_minor>=0),'
        'cost_minor_snapshot INTEGER NOT NULL CHECK(cost_minor_snapshot>=0),'
        'line_total_minor INTEGER NOT NULL CHECK(line_total_minor>=0))',
    "CREATE TABLE purchases("
        "id INTEGER PRIMARY KEY,"
        "invoice_number TEXT NOT NULL UNIQUE,"
        "party_type TEXT NOT NULL DEFAULT 'supplier' CHECK(party_type IN('supplier','customer','employee')),"
        "party_id INTEGER,"
        "payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','credit','bank')),"
        "status TEXT NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted','void')),"
        "subtotal_minor INTEGER NOT NULL DEFAULT 0 CHECK(subtotal_minor>=0),"
        "discount_minor INTEGER NOT NULL DEFAULT 0 CHECK(discount_minor>=0),"
        "total_minor INTEGER NOT NULL DEFAULT 0 CHECK(total_minor>=0),"
        "paid_minor INTEGER NOT NULL DEFAULT 0 CHECK(paid_minor>=0),"
        "created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        "CHECK(total_minor=subtotal_minor-discount_minor),"
        "CHECK(paid_minor<=total_minor),"
        "CHECK(party_id IS NOT NULL OR paid_minor=total_minor))",
    'CREATE TABLE purchase_items('
        'id INTEGER PRIMARY KEY,'
        'purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE RESTRICT,'
        'product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,'
        'description TEXT NOT NULL,'
        'qty_milli INTEGER NOT NULL CHECK(qty_milli>0),'
        'unit_cost_minor INTEGER NOT NULL CHECK(unit_cost_minor>=0),'
        'line_total_minor INTEGER NOT NULL CHECK(line_total_minor>=0))',
    "CREATE TABLE inventory_movements("
        "id INTEGER PRIMARY KEY,"
        "product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,"
        "sale_item_id INTEGER REFERENCES sale_items(id) ON DELETE RESTRICT,"
        "purchase_item_id INTEGER REFERENCES purchase_items(id) ON DELETE RESTRICT,"
        "source TEXT NOT NULL CHECK(source IN('opening','sale','purchase','adjustment','return')),"
        "qty_delta_milli INTEGER NOT NULL CHECK(qty_delta_milli<>0),"
        "created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        "CHECK(sale_item_id IS NULL OR purchase_item_id IS NULL))",
    'CREATE TABLE expenses('
        'id INTEGER PRIMARY KEY,'
        'account_code TEXT,'
        'category TEXT NOT NULL,'
        'title TEXT NOT NULL,'
        'amount_minor INTEGER NOT NULL CHECK(amount_minor>0),'
        'created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)',
    "CREATE TABLE cash_transactions("
        "id INTEGER PRIMARY KEY,"
        "direction TEXT NOT NULL CHECK(direction IN('in','out')),"
        "payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','bank')),"
        "amount_minor INTEGER NOT NULL CHECK(amount_minor>0),"
        "sale_id INTEGER REFERENCES sales(id) ON DELETE RESTRICT,"
        "purchase_id INTEGER REFERENCES purchases(id) ON DELETE RESTRICT,"
        "expense_id INTEGER REFERENCES expenses(id) ON DELETE RESTRICT,"
        "description TEXT,"
        "created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        "CHECK((sale_id IS NOT NULL)+(purchase_id IS NOT NULL)+(expense_id IS NOT NULL)<=1))",
    "CREATE TABLE vouchers("
        "id INTEGER PRIMARY KEY,"
        "voucher_number TEXT NOT NULL UNIQUE,"
        "voucher_type TEXT NOT NULL CHECK(voucher_type IN('receipt','payment')),"
        "party_type TEXT NOT NULL CHECK(party_type IN('customer','supplier','employee')),"
        "party_id INTEGER,"
        "sale_id INTEGER REFERENCES sales(id) ON DELETE RESTRICT,"
        "purchase_id INTEGER REFERENCES purchases(id) ON DELETE RESTRICT,"
        "payment_method TEXT NOT NULL DEFAULT 'cash' CHECK(payment_method IN('cash','bank')),"
        "amount_minor INTEGER NOT NULL CHECK(amount_minor>0),"
        "description TEXT,"
        "created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)",
    "CREATE TABLE accounts("
        "id INTEGER PRIMARY KEY,"
        "code TEXT NOT NULL UNIQUE,"
        "name TEXT NOT NULL,"
        "account_type TEXT NOT NULL CHECK(account_type IN('asset','liability','equity','income','expense')))",
    'CREATE TABLE journal_entries('
        'id INTEGER PRIMARY KEY,'
        'reference TEXT UNIQUE,'
        'description TEXT,'
        'posted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)',
    'CREATE TABLE journal_lines('
        'id INTEGER PRIMARY KEY,'
        'entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE RESTRICT,'
        'account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,'
        "party_type TEXT CHECK(party_type IN('customer','supplier','employee')),"
        'party_id INTEGER,'
        'debit_minor INTEGER NOT NULL DEFAULT 0 CHECK(debit_minor>=0),'
        'credit_minor INTEGER NOT NULL DEFAULT 0 CHECK(credit_minor>=0),'
        'CHECK((debit_minor>0 AND credit_minor=0) OR (credit_minor>0 AND debit_minor=0)))',
    'CREATE INDEX idx_products_group ON products(group_id)',
    'CREATE INDEX idx_products_sku ON products(sku)',
    'CREATE INDEX idx_sales_party ON sales(party_type,party_id)',
    'CREATE INDEX idx_sale_items_sale ON sale_items(sale_id)',
    'CREATE INDEX idx_sale_items_product ON sale_items(product_id)',
    'CREATE INDEX idx_purchases_party ON purchases(party_type,party_id)',
    'CREATE INDEX idx_purchase_items_purchase ON purchase_items(purchase_id)',
    'CREATE INDEX idx_inventory_product_date ON inventory_movements(product_id,created_at)',
    'CREATE INDEX idx_vouchers_party ON vouchers(party_type,party_id)',
    'CREATE INDEX idx_journal_lines_entry ON journal_lines(entry_id)',
    'CREATE INDEX idx_journal_lines_account ON journal_lines(account_id)',
    'CREATE INDEX idx_journal_lines_party ON journal_lines(party_type,party_id)',
  ];
}
