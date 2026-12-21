import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

enum PartyType { customer, supplier, employee }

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
  final AppDatabase _db;

  PartiesRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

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

  Future<int> addCustomer({required String name, String? phone}) =>
      add(PartyType.customer, name: name, phone: phone);

  Future<int> addSupplier({required String name, String? phone}) =>
      add(PartyType.supplier, name: name, phone: phone);

  Future<int> addEmployee({required String name, String? phone}) =>
      add(PartyType.employee, name: name, phone: phone);

  Future<int> add(
    PartyType type, {
    required String name,
    String? phone,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Name cannot be empty.');
    }
    final db = await _db.database;
    return db.insert(
      _tableFor(type),
      {
        'name': cleanName,
        'phone': (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
        'active': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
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
        'active': record.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [record.id],
    );
    if (updated == 0) {
      throw StateError('Party not found: ${record.id}');
    }
  }

  Future<void> setCustomerActive(int id, bool active) =>
      setActive(PartyType.customer, id, active);

  Future<void> setSupplierActive(int id, bool active) =>
      setActive(PartyType.supplier, id, active);

  Future<void> setEmployeeActive(int id, bool active) =>
      setActive(PartyType.employee, id, active);

  Future<void> setActive(PartyType type, int id, bool active) async {
    final db = await _db.database;
    await db.update(
      _tableFor(type),
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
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
