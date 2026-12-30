import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

enum PartyType { customer, supplier, employee }

extension PartyTypeValue on PartyType {
  String get dbValue {
    switch (this) {
      case PartyType.customer:
        return 'customer';
      case PartyType.supplier:
        return 'supplier';
      case PartyType.employee:
        return 'employee';
    }
  }
}

class PartyRecord {
  final int? id;
  final String name;
  final String? phone;
  final String? address;
  final int openingBalanceMinor;
  final bool isActive;

  const PartyRecord({
    this.id,
    required this.name,
    this.phone,
    this.address,
    this.openingBalanceMinor = 0,
    this.isActive = true,
  });

  factory PartyRecord.fromMap(Map<String, Object?> map) {
    return PartyRecord(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      address: map['address'] as String?,
      openingBalanceMinor: (map['opening_balance_minor'] as int?) ?? 0,
      isActive: ((map['active'] as int?) ?? 1) == 1,
    );
  }

  PartyRecord copyWith({
    int? id,
    String? name,
    String? phone,
    String? address,
    int? openingBalanceMinor,
    bool? isActive,
  }) {
    return PartyRecord(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
      isActive: isActive ?? this.isActive,
    );
  }
}

class PartiesRepository {
  final AppDatabase _db;

  PartiesRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  static String _escapeLike(String input) =>
      input.replaceAll('\\', '\\\\').replaceAll('%', '\%').replaceAll('_', '\_');

  Future<List<PartyRecord>> getCustomers({bool includeInactive = false}) =>
      getByType(PartyType.customer, includeInactive: includeInactive);

  Future<List<PartyRecord>> getSuppliers({bool includeInactive = false}) =>
      getByType(PartyType.supplier, includeInactive: includeInactive);

  Future<List<PartyRecord>> getEmployees({bool includeInactive = false}) =>
      getByType(PartyType.employee, includeInactive: includeInactive);

  Future<PartyRecord?> getById(PartyType type, int id) async {
    final db = await _db.database;
    final rows = await db.query(
      _tableFor(type),
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PartyRecord.fromMap(rows.first);
  }

  Future<List<PartyRecord>> getByType(
    PartyType type, {
    bool includeInactive = false,
    String? search,
    int? limit,
  }) async {
    final db = await _db.database;
    final where = <String>[];
    final args = <Object?>[];

    if (!includeInactive) {
      where.add('active = 1');
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${_escapeLike(search.trim())}%';
      where.add("(name LIKE ? ESCAPE '\\' OR phone LIKE ? ESCAPE '\\')");
      args.addAll([q, q]);
    }

    final rows = await db.query(
      _tableFor(type),
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(PartyRecord.fromMap).toList();
  }

  Future<int> addCustomer({
    required String name,
    String? phone,
    String? address,
    int openingBalanceMinor = 0,
  }) =>
      add(
        PartyType.customer,
        name: name,
        phone: phone,
        address: address,
        openingBalanceMinor: openingBalanceMinor,
      );

  Future<int> addSupplier({
    required String name,
    String? phone,
    String? address,
    int openingBalanceMinor = 0,
  }) =>
      add(
        PartyType.supplier,
        name: name,
        phone: phone,
        address: address,
        openingBalanceMinor: openingBalanceMinor,
      );

  Future<int> addEmployee({
    required String name,
    String? phone,
    String? address,
    int openingBalanceMinor = 0,
  }) =>
      add(
        PartyType.employee,
        name: name,
        phone: phone,
        address: address,
        openingBalanceMinor: openingBalanceMinor,
      );

  Future<int> add(
    PartyType type, {
    required String name,
    String? phone,
    String? address,
    int openingBalanceMinor = 0,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Name cannot be empty.');
    }
    final db = await _db.database;
    try {
      return await db.insert(
      _tableFor(type),
      {
        'name': cleanName,
        'phone': (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
        'address':
            (address == null || address.trim().isEmpty) ? null : address.trim(),
        'opening_balance_minor': openingBalanceMinor,
        'active': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw const _DuplicatePhone();
      rethrow;
    }
  }

  Future<void> updateDetails(PartyType type, PartyRecord record) async {
    if (record.id == null) {
      throw ArgumentError('Party id is required for update.');
    }
    final cleanName = record.name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Name cannot be empty.');
    }
    final db = await _db.database;
    final updated = await db.update(
      _tableFor(type),
      {
        'name': cleanName,
        'phone': (record.phone == null || record.phone!.trim().isEmpty)
            ? null
            : record.phone!.trim(),
        'address': (record.address == null || record.address!.trim().isEmpty)
            ? null
            : record.address!.trim(),
        'opening_balance_minor': record.openingBalanceMinor,
        'active': record.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [record.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    if (updated == 0) {
      throw StateError('Party not found: ${record.id}');
    }
  }

  Future<int> setCustomerActive(int id, bool active) =>
      setActive(PartyType.customer, id, active);

  Future<int> setSupplierActive(int id, bool active) =>
      setActive(PartyType.supplier, id, active);

  Future<int> setEmployeeActive(int id, bool active) =>
      setActive(PartyType.employee, id, active);

  Future<int> setActive(PartyType type, int id, bool active) async {
    final db = await _db.database;
    final updated = await db.update(
      _tableFor(type),
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('Party not found: $id');
    }
    return updated;
  }

  Future<void> delete(PartyType type, int id) async {
    final db = await _db.database;
    final partyStr = type.dbValue;
    final refs = await db.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM sales WHERE party_type = ? AND party_id = ?) +
        (SELECT COUNT(*) FROM purchases WHERE party_type = ? AND party_id = ?) +
        (SELECT COUNT(*) FROM vouchers WHERE party_type = ? AND party_id = ?) +
        (SELECT COUNT(*) FROM journal_lines WHERE party_type = ? AND party_id = ?) AS cnt
    ''', [partyStr, id, partyStr, id, partyStr, id, partyStr, id]);
    final count = (refs.first['cnt'] as int?) ?? 0;
    if (count > 0) {
      throw StateError('لا يمكن حذف الطرف لوجود معاملات مرتبطة به');
    }
    final balance = await getBalance(type, id);
    if (balance != 0) {
      throw StateError('لا يمكن حذف الطرف قبل تصفية الرصيد');
    }
    final deleted = await db.delete(
      _tableFor(type),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (deleted == 0) {
      throw StateError('Party not found: $id');
    }
  }

  Future<int> getBalance(PartyType type, int id) async {
    final db = await _db.database;
    final partyStr = type.dbValue;
    final partyRows = await db.query(
      _tableFor(type),
      columns: ['opening_balance_minor'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (partyRows.isEmpty) return 0;
    final opening = (partyRows.first['opening_balance_minor'] as int?) ?? 0;

    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(
        CASE
          WHEN ? = 'customer' THEN (total_minor - paid_minor)
          WHEN ? = 'supplier' THEN -(total_minor - paid_minor)
          ELSE 0
        END
      ), 0) AS bal
      FROM (
        SELECT total_minor, paid_minor FROM sales
          WHERE status = 'posted' AND party_type = ? AND party_id = ?
        UNION ALL
        SELECT -r.credit_minor, 0 FROM sale_returns r JOIN sales s ON s.id = r.sale_id
          WHERE s.party_type = ? AND s.party_id = ?
        UNION ALL
        SELECT r.credit_minor, 0 FROM purchase_returns r JOIN purchases x ON x.id = r.purchase_id
          WHERE x.party_type = ? AND x.party_id = ?
        UNION ALL
        SELECT CASE voucher_type WHEN 'payment' THEN amount_minor ELSE 0 END,
               CASE voucher_type WHEN 'receipt' THEN amount_minor ELSE 0 END
          FROM vouchers WHERE sale_id IS NULL AND purchase_id IS NULL AND voided=0 AND party_type = ? AND party_id = ?
        UNION ALL
        SELECT -total_minor, -paid_minor FROM purchases
          WHERE status = 'posted' AND party_type = ? AND party_id = ?
      )
    ''', [partyStr, partyStr, ...List.filled(5, [partyStr, id]).expand((pair) => pair)]);

    final txBalance = (rows.first['bal'] as int?) ?? 0;
    return opening + txBalance;
  }

  String _tableFor(PartyType type) {
    switch (type) {
      case PartyType.customer:
        return 'customers';
      case PartyType.supplier:
        return 'suppliers';
      case PartyType.employee:
        return 'employees';
    }
  }
}

class _DuplicatePhone implements Exception {
  const _DuplicatePhone();
  @override
  String toString() => 'رقم الهاتف مسجل لشخص آخر، استخدم رقماً مختلفاً أو اتركه فارغاً';
}
