import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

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

  Future<List<PartyRecord>> getCustomers({bool includeInactive = false}) async {
    return _getAll('customers', includeInactive: includeInactive);
  }

  Future<List<PartyRecord>> getSuppliers({bool includeInactive = false}) async {
    return _getAll('suppliers', includeInactive: includeInactive);
  }

  Future<int> addCustomer({required String name, String? phone}) async {
    return _insert('customers', name: name, phone: phone);
  }

  Future<int> addSupplier({required String name, String? phone}) async {
    return _insert('suppliers', name: name, phone: phone);
  }

  Future<void> setCustomerActive(int id, bool active) async {
    await _setActive('customers', id, active);
  }

  Future<void> setSupplierActive(int id, bool active) async {
    await _setActive('suppliers', id, active);
  }

  Future<List<PartyRecord>> _getAll(
    String table, {
    required bool includeInactive,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      table,
      where: includeInactive ? null : 'active = 1',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(PartyRecord.fromMap).toList();
  }

  Future<int> _insert(
    String table, {
    required String name,
    String? phone,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Name cannot be empty.');
    }
    final db = await _db.database;
    return db.insert(
      table,
      {
        'name': cleanName,
        'phone': (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
        'active': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<void> _setActive(String table, int id, bool active) async {
    final db = await _db.database;
    await db.update(
      table,
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
