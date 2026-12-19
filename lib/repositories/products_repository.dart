import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product.dart';

class ProductsRepository {
  final AppDatabase _db;

  ProductsRepository({AppDatabase? database}) : _db = database ?? AppDatabase.instance;

  Future<List<Product>> getAll({bool includeInactive = false, String? search}) async {
    final db = await _db.database;
    final where = <String>[];
    final args = <Object?>[];

    if (!includeInactive) {
      where.add('active = 1');
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${search.trim()}%';
      where.add('(name LIKE ? OR sku LIKE ? OR barcode LIKE ?)');
      args.addAll([q, q, q]);
    }

    final rows = await db.query(
      'products',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query('products', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<int> createWithOpeningStock(Product product) async {
    _validateProduct(product);

    return _db.transaction<int>((txn) async {
      final id = await txn.insert(
        'products',
        product.toInsertMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      if (product.stockMilli > 0) {
        await txn.insert('inventory_movements', {
          'product_id': id,
          'source': 'opening',
          'qty_delta_milli': product.stockMilli,
        });
      }
      return id;
    });
  }

  Future<void> updateDetails(Product product) async {
    if (product.id == null) {
      throw ArgumentError('Product id is required for update.');
    }
    _validateProduct(product);

    final db = await _db.database;
    final updated = await db.update(
      'products',
      {
        'sku': (product.sku?.trim().isEmpty ?? true) ? null : product.sku!.trim(),
        'barcode': (product.barcode?.trim().isEmpty ?? true) ? null : product.barcode!.trim(),
        'name': product.name.trim(),
        'buy_price_minor': product.buyPriceMinor,
        'sell_price_minor': product.sellPriceMinor,
        'active': product.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [product.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    if (updated == 0) {
      throw StateError('Product not found: ${product.id}');
    }
  }

  Future<void> setActive(int id, bool active) async {
    final db = await _db.database;
    await db.update(
      'products',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  void _validateProduct(Product product) {
    if (product.name.trim().isEmpty) {
      throw ArgumentError('Product name cannot be empty.');
    }
    if (product.buyPriceMinor < 0 || product.sellPriceMinor < 0) {
      throw ArgumentError('Prices cannot be negative.');
    }
    if (product.stockMilli < 0) {
      throw ArgumentError('Initial stock cannot be negative.');
    }
  }
}
