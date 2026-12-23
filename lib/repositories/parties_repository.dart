import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

enum PartyType { customer, supplier, employee }

// هذا الكلاس كان موجود في ملفك الأصلي - الشاشات تعتمد عليه
// لا تحذفه ولا تغير أسماء حقوله
class PartyRecord {
  final int? id;
  final String name;
  final String? phone;
  final bool isActive;

  const PartyRecord({
    this.id,
    required this.name,
    this.phone,
    this.isActive = true,
  });

  factory PartyRecord.fromMap(Map<String, Object?> map) {
    return PartyRecord(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      isActive: ((map['active'] as int?) ?? 1) == 1,
    );
  }
}

class PartiesRepository {
  final AppDatabase _db = AppDatabase.instance;

  String _tableFor(PartyType type) {
    switch (type) {
      case PartyType.supplier:
        return 'suppliers';
      case PartyType.employee:
        return 'employees';
      case PartyType.customer:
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
        return 'customer';
    }
  }

  // ===== الشاشات القديمة - ترجع PartyRecord =====

  Future<List<PartyRecord>> getCustomers({bool includeInactive = false}) =>
      getByType(PartyType.customer, includeInactive: includeInactive);

  Future<List<PartyRecord>> getSuppliers({bool includeInactive = false}) =>
      getByType(PartyType.supplier, includeInactive: includeInactive);

  Future<List<PartyRecord>> getEmployees({bool includeInactive = false}) =>
      getByType(PartyType.employee, includeInactive: includeInactive);

  Future<List<PartyRecord>> getByType(
    PartyType type, {
    bool includeInactive = false,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      _tableFor(type),
      where: includeInactive ? null : 'active = 1',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(PartyRecord.fromMap).toList();
  }

  // اسم بديل للفواتير
  Future<List<PartyRecord>> getAll(PartyType type) => getByType(type);

  // ===== الإضافة مع الرصيد الافتتاحي =====

  Future<int> addCustomer({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) =>
      add(PartyType.customer,
          name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);

  Future<int> addSupplier({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) =>
      add(PartyType.supplier,
          name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);

  Future<int> addEmployee({
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) =>
      add(PartyType.employee,
          name: name, phone: phone, openingBalanceMinor: openingBalanceMinor);

  Future<int> add(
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
        PartyType.supplier => ChartOfAccounts.accountsPayableCode,
        PartyType.employee => ChartOfAccounts.employeeReceivableCode,
        PartyType.customer => ChartOfAccounts.accountsReceivableCode,
      };

      final partyAccountId = accountsByCode[partyAccountCode];
      final equityAccountId = accountsByCode[ChartOfAccounts.equityCode];
      if (partyAccountId == null || equityAccountId == null) {
        throw StateError('شجرة الحسابات غير مكتملة');
      }

      final entryId = await txn.insert('journal_entries', {
        'reference': 'OPEN-${partyTypeStr.toUpperCase()}-$partyId',
        'description': 'رصيد افتتاحي - $partyTypeStr: $cleanName',
      });

      if (type == PartyType.supplier) {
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

  // ===== التعديل والإيقاف - أسماء قديمة =====

  Future<void> updateDetails(PartyType type, PartyRecord record) async {
    if (record.id == null) throw ArgumentError('Party id is required');
    final db = await _db.database;
    await db.update(
      _tableFor(type),
      {
        'name': record.name.trim(),
        'phone': record.phone?.trim(),
        'active': record.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<void> setActive(PartyType type, int id, bool active) async {
    final db = await _db.database;
    await db.update(
      _tableFor(type),
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> setCustomerActive(int id, bool active) =>
      setActive(PartyType.customer, id, active);

  Future<void> setSupplierActive(int id, bool active) =>
      setActive(PartyType.supplier, id, active);

  Future<void> setEmployeeActive(int id, bool active) =>
      setActive(PartyType.employee, id, active);

  // ===== الرصيد وكشف الحساب =====

  Future<int> getBalanceMinor(PartyType type, int partyId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(debit_minor),0) AS total_debit,
             COALESCE(SUM(credit_minor),0) AS total_credit
      FROM journal_lines WHERE party_type = ? AND party_id = ?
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
