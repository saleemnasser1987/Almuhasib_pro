import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product_group.dart';

class ProductGroupsRepository {
  final AppDatabase _db;

  ProductGroupsRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  Future<List<ProductGroup>> getAll({bool includeInactive = false}) async {
    final db = await _db.database;
    final rows = await db.query(
      'product_groups',
      where: includeInactive ? null : 'active = 1',
      orderBy: 'code ASC, name COLLATE NOCASE ASC',
    );
    return rows.map(ProductGroup.fromMap).toList();
  }

  Future<ProductGroup?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'product_groups',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProductGroup.fromMap(rows.first);
  }

  Future<ProductGroup?> getByCode(String code) async {
    final db = await _db.database;
    final rows = await db.query(
      'product_groups',
      where: 'code = ?',
      whereArgs: [code.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProductGroup.fromMap(rows.first);
  }

  Future<int> add(String name, {String? code}) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('اسم المجموعة مطلوب');
    }

    return _db.transaction<int>((txn) async {
      var cleanCode = (code ?? '').trim();
      if (cleanCode.isEmpty) {
        final rows = await txn.rawQuery('''
          SELECT code FROM product_groups
          WHERE code GLOB '[0-9]*'
          ORDER BY CAST(code AS INTEGER) DESC
          LIMIT 1
        ''');
        final lastNum = rows.isEmpty
            ? 0
            : (int.tryParse(rows.first['code'] as String? ?? '0') ?? 0);
        cleanCode = (lastNum + 1).toString().padLeft(3, '0');
      }

      final dupName = await txn.query(
        'product_groups',
        columns: ['id'],
        where: 'LOWER(TRIM(name)) = LOWER(?)',
        whereArgs: [cleanName],
        limit: 1,
      );
      if (dupName.isNotEmpty) {
        throw StateError('اسم المجموعة مكرر: $cleanName');
      }

      final dupCode = await txn.query(
        'product_groups',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: [cleanCode],
        limit: 1,
      );
      if (dupCode.isNotEmpty) {
        throw StateError('رمز المجموعة مكرر: $cleanCode');
      }

      return txn.insert(
        'product_groups',
        {
          'code': cleanCode,
          'name': cleanName,
          'next_item_seq': 0,
          'active': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    });
  }

  Future<void> updateDetails(ProductGroup group) async {
    if (group.id == null) {
      throw ArgumentError('معرف المجموعة مطلوب للتعديل');
    }
    final cleanName = group.name.trim();
    final cleanCode = group.code.trim();
    if (cleanName.isEmpty || cleanCode.isEmpty) {
      throw ArgumentError('اسم ورمز المجموعة مطلوبان');
    }

    final db = await _db.database;
    final updated = await db.update(
      'product_groups',
      {
        'code': cleanCode,
        'name': cleanName,
        'active': group.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [group.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    if (updated == 0) {
      throw StateError('المجموعة غير موجودة: ${group.id}');
    }
  }

  Future<int> setActive(int id, bool active) async {
    final db = await _db.database;
    final updated = await db.update(
      'product_groups',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('المجموعة غير موجودة: $id');
    }
    return updated;
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    final refs = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM products WHERE group_id = ?',
      [id],
    );
    final count = (refs.first['cnt'] as int?) ?? 0;
    if (count > 0) {
      throw StateError('لا يمكن حذف المجموعة لارتباطها بأصناف ($count)');
    }
    final deleted = await db.delete(
      'product_groups',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (deleted == 0) {
      throw StateError('المجموعة غير موجودة: $id');
    }
  }

  Future<String> reserveNextSku(int groupId, {Transaction? txn}) async {
    Future<String> run(Transaction t) async {
      final rows = await t.query(
        'product_groups',
        columns: ['code', 'next_item_seq', 'active'],
        where: 'id = ?',
        whereArgs: [groupId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('المجموعة غير موجودة: $groupId');
      }
      final row = rows.first;
      if (((row['active'] as int?) ?? 1) != 1) {
        throw StateError('المجموعة غير نشطة: $groupId');
      }
      final code = (row['code'] as String).trim();
      final nextSeq = ((row['next_item_seq'] as int?) ?? 0) + 1;
      await t.update(
        'product_groups',
        {'next_item_seq': nextSeq},
        where: 'id = ?',
        whereArgs: [groupId],
      );
      final codePart = code.padLeft(3, '0');
      final seqPart = nextSeq.toString().padLeft(4, '0');
      return '$codePart-$seqPart';
    }

    if (txn != null) return run(txn);
    return _db.transaction<String>(run);
  }

  Future<int> ensureDefaultGroup() async {
    return _db.transaction<int>((txn) async {
      final existing = await txn.query(
        'product_groups',
        columns: ['id'],
        where: 'active = 1',
        orderBy: 'id ASC',
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return existing.first['id'] as int;
      }

      final byCode = await txn.query(
        'product_groups',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: ['001'],
        limit: 1,
      );
      if (byCode.isNotEmpty) {
        final id = byCode.first['id'] as int;
        await txn.update(
          'product_groups',
          {'active': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
        return id;
      }

      final insertedId = await txn.insert(
        'product_groups',
        {
          'code': '001',
          'name': 'عام',
          'next_item_seq': 0,
          'active': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (insertedId > 0) {
        return insertedId;
      }

      final fallback = await txn.query(
        'product_groups',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: ['001'],
        limit: 1,
      );
      return fallback.first['id'] as int;
    });
  }
}
