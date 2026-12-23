import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

enum PartyType { customer, supplier, employee }

class PartiesRepository {
  final AppDatabase _db = AppDatabase.instance;

  String _tableFor(PartyType type) {
    switch (type) {
      case PartyType.supplier:
        return 'suppliers';
      case PartyType.employee:
        return 'employees';
      case PartyType.customer:
      default:
        return 'customers';
    }
  }

  String _partyTypeString(PartyType type) {
    switch (type) {
      case PartyType.supplier:
        return 'supplier';
      case PartyType.employee:
        return 'employee';
      case PartyType.customer:
      default:
        return 'customer';
    }
  }

  // ============ دوال الشاشات القديمة - لا تغير أسماءها ============

  Future<List<Map<String, dynamic>>> getCustomers() async {
    final db = await _db.database;
    return db.query('customers',
        columns: ['id', 'name', 'phone', 'active'],
        where: 'active = 1',
        orderBy: 'name COLLATE NOCASE ASC');
  }

  Future<List<Map<String, dynamic>>> getSuppliers() async {
    final db = await _db.database;
    return db.query('suppliers',
        columns: ['id', 'name', 'phone', 'active'],
        where: 'active = 1',
        orderBy: 'name COLLATE NOCASE ASC');
  }

  Future<List<Map<String, dynamic>>> getEmployees() async {
    final db = await _db.database;
    return db.query('employees',
        columns: ['id', 'name', 'phone', 'active'],
        where: 'active = 1',
        orderBy: 'name COLLATE NOCASE ASC');
  }

  // دالة عامة - للفواتير
  Future<List<Map<String, dynamic>>> getAll(PartyType type) async {
    final db = await _db.database;
    return db.query(_tableFor(type),
        columns: ['id', 'name', 'phone', 'active'],
        where: 'active = 1',
        orderBy: 'name COLLATE NOCASE ASC');
  }

  // ============ الإضافة مع الرصيد الافتتاحي بقيد ============
  // openingBalanceMinor بالهللة: 100.50 = 10050

  Future<int> addCustomer({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) {
    return _add(PartyType.customer,
        name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);
  }

  Future<int> addSupplier({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) {
    return _add(PartyType.supplier,
        name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);
  }

  Future<int> addEmployee({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) {
    return _add(PartyType.employee,
        name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);
  }

  // دالة عامة - نفس الشي، عشان أي كود قديم ينادي add
  Future<int> add(
    PartyType type, {
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) {
    return _add(type,
        name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);
  }

  Future<int> _add(
    PartyType type, {
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('اسم الطرف مطلوب');
    if (openingBalanceMinor < 0) {
      throw ArgumentError('الرصيد الافتتاحي لا يمكن أن يكون سالباً');
    }

    // مهم: نستخدم _db.transaction مو db.transaction
    return _db.transaction<int>((txn) async {
      final partyId = await txn.insert(_tableFor(type), {
        'name': cleanName,
        'phone': phone?.trim(),
        'active': 1,
      });

      if (openingBalanceMinor == 0) return partyId;

      final accountsByCode = await ChartOfAccounts.ensureDefaults(txn);
      final partyTypeStr = _partyTypeString(type);

      final partyAccountCode = switch (type) {
        PartyType.supplier => ChartOfAccounts.accountsPayableCode, // 2010
        PartyType.employee => ChartOfAccounts.employeeReceivableCode, // 1130
        PartyType.customer => ChartOfAccounts.accountsReceivableCode, // 1120
      };

      final partyAccountId = accountsByCode[partyAccountCode];
      final equityAccountId = accountsByCode[ChartOfAccounts.equityCode]; // 3010
      if (partyAccountId == null || equityAccountId == null) {
        throw StateError('شجرة الحسابات غير مكتملة');
      }

      final entryId = await txn.insert('journal_entries', {
        'reference': 'OPEN-${partyTypeStr.toUpperCase()}-$partyId',
        'description': 'رصيد افتتاحي - $partyTypeStr: $cleanName',
      });

      if (type == PartyType.supplier) {
        // مورد: له عليك
        // من حـ / رأس المال 3010 مدين
        // إلى حـ / الموردين 2010 دائن
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': equityAccountId,
          'debit_minor': openingBalanceMinor,
          'credit_minor': 0,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': partyAccountId,
          'debit_minor': 0,
          'credit_minor': openingBalanceMinor,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
      } else {
        // عميل / موظف: عليه لك
        // من حـ / العملاء 1120 مدين
        // إلى حـ / رأس المال 3010 دائن
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': partyAccountId,
          'debit_minor': openingBalanceMinor,
          'credit_minor': 0,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': equityAccountId,
          'debit_minor': 0,
          'credit_minor': openingBalanceMinor,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
      }
      return partyId;
    });
  }

  // ============ التعديل والإيقاف - أسماء قديمة ============

  Future<int> updateDetails(
    PartyType type,
    int id, {
    required String name,
    String? phone,
  }) async {
    final db = await _db.database;
    return db.update(
      _tableFor(type),
      {'name': name.trim(), 'phone': phone?.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // اسم بديل - عشان لو شاشة تنادي update
  Future<int> update(
    PartyType type,
    int id, {
    required String name,
    String? phone,
  }) =>
      updateDetails(type, id, name: name, phone: phone);

  Future<int> setActive(PartyType type, int id, bool active) async {
    final db = await _db.database;
    return db.update(
      _tableFor(type),
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deactivate(PartyType type, int id) => setActive(type, id, false);
  Future<int> activate(PartyType type, int id) => setActive(type, id, true);

  // ============ الرصيد وكشف الحساب ============

  Future<int> getBalanceMinor(PartyType type, int partyId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(debit_minor),0) AS total_debit,
             COALESCE(SUM(credit_minor),0) AS total_credit
      FROM journal_lines
      WHERE party_type = ? AND party_id = ?
      ''',
      [_partyTypeString(type), partyId],
    );
    final debit = (rows.first['total_debit'] as int?) ?? 0;
    final credit = (rows.first['total_credit'] as int?) ?? 0;
    if (type == PartyType.supplier) return credit - debit;
    return debit - credit;
  }

  Future<List<Map<String, dynamic>>> getStatement(
      PartyType type, int partyId) async {
    final db = await _db.database;
    return db.rawQuery(
      '''
      SELECT je.id AS entry_id, je.reference AS reference,
             je.description AS description, je.posted_at AS posted_at,
             jl.debit_minor AS debit_minor, jl.credit_minor AS credit_minor
      FROM journal_lines jl
      JOIN journal_entries je ON je.id = jl.entry_id
      WHERE jl.party_type = ? AND jl.party_id = ?
      ORDER BY je.id ASC
      ''',
      [_partyTypeString(type), partyId],
    );
  }
}
