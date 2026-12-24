import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/product.dart';
import 'product_groups_repository.dart';

class ProductsRepository {
  final AppDatabase _db;
  final ProductGroupsRepository _groupsRepo;

  ProductsRepository({
    AppDatabase? database,
    ProductGroupsRepository? groupsRepository,
  })  : _db = database ?? AppDatabase.instance,
        _groupsRepo = groupsRepository ??
            ProductGroupsRepository(database: database ?? AppDatabase.instance);

  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  Future<List<Product>> getAll({
    int? groupId,
    bool includeInactive = false,
    String? search,
    int? limit,
  }) async {
    final db = await _db.database;
    final where = <String>[];
    final args = <Object?>[];

    if (groupId != null) {
      where.add('group_id = ?');
      args.add(groupId);
    }
    if (!includeInactive) {
      where.add('active = 1');
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${_escapeLike(search.trim())}%';
      where.add(
        "(name LIKE ? ESCAPE '\\' OR sku LIKE ? ESCAPE '\\' OR barcode LIKE ? ESCAPE '\\')",
      );
      args.addAll([q, q, q]);
    }

    final rows = await db.query(
      'products',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<int> createWithOpeningStock(Product product) async {
    _validateProduct(product);
    if (product.groupId <= 0) {
      throw ArgumentError('يجب اختيار مجموعة للصنف');
    }

    return _db.transaction<int>((txn) async {
      final generatedSku = await _groupsRepo.reserveNextSku(
        product.groupId,
        txn: txn,
      );
      final initialAvg = product.avgCostMinor > 0
          ? product.avgCostMinor
          : product.lastCostMinor;
      final initialLast = product.lastCostMinor > 0
          ? product.lastCostMinor
          : initialAvg;

      final payload = product
          .copyWith(
            sku: generatedSku,
            lastCostMinor: initialLast,
            avgCostMinor: initialAvg,
          )
          .toInsertMap();

      final id = await txn.insert(
        'products',
        payload,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      if (product.stockMilli > 0) {
        await txn.insert('inventory_movements', {
          'product_id': id,
          'source': 'opening',
          'qty_delta_milli': product.stockMilli,
        });

        final openingValue = product.stockMilli * initialAvg ~/ 1000;
        if (openingValue > 0) {
          final accounts = await ChartOfAccounts.ensureDefaults(txn);
          final entryId = await txn.insert('journal_entries', {
            'reference': 'OPN-PRD-$id',
            'description':
                'رصيد افتتاحي للصنف ${product.name} ($generatedSku)',
          });
          await txn.insert('journal_lines', {
            'entry_id': entryId,
            'account_id': accounts[ChartOfAccounts.inventoryCode]!,
            'debit_minor': openingValue,
            'credit_minor': 0,
          });
          await txn.insert('journal_lines', {
            'entry_id': entryId,
            'account_id': accounts[ChartOfAccounts.equityCode]!,
            'debit_minor': 0,
            'credit_minor': openingValue,
          });
        }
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
      product.toUpdateMap(),
      where: 'id = ?',
      whereArgs: [product.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    if (updated == 0) {
      throw StateError('Product not found: ${product.id}');
    }
  }

  Future<void> adjustStock({
    required int productId,
    required int qtyDeltaMilli,
    required String reason,
  }) async {
    if (qtyDeltaMilli == 0) {
      throw ArgumentError('كمية التسوية لا يمكن أن تكون صفراً');
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw ArgumentError('سبب التسوية مطلوب');
    }

    await _db.transaction<void>((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['name', 'stock_milli', 'avg_cost_minor'],
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('الصنف غير موجود: $productId');
      }
      final row = rows.first;
      final currentStock = (row['stock_milli'] as int?) ?? 0;
      final newStock = currentStock + qtyDeltaMilli;
      if (newStock < 0) {
        throw StateError('الرصيد بعد التسوية لا يمكن أن يكون سالباً');
      }
      final avgCost = (row['avg_cost_minor'] as int?) ?? 0;
      final valueMinor = qtyDeltaMilli.abs() * avgCost ~/ 1000;

      await txn.update(
        'products',
        {'stock_milli': newStock},
        where: 'id = ?',
        whereArgs: [productId],
      );

      final movementId = await txn.insert('inventory_movements', {
        'product_id': productId,
        'source': 'adjustment',
        'qty_delta_milli': qtyDeltaMilli,
      });

      if (valueMinor > 0) {
        final accounts = await ChartOfAccounts.ensureDefaults(txn);
        final entryId = await txn.insert('journal_entries', {
          'reference': 'ADJ-$movementId',
          'description':
              'تسوية مخزون #$movementId (${row['name']}) - $cleanReason',
        });
        final isIncrease = qtyDeltaMilli > 0;
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': accounts[isIncrease
              ? ChartOfAccounts.inventoryCode
              : ChartOfAccounts.inventoryAdjustmentCode]!,
          'debit_minor': valueMinor,
          'credit_minor': 0,
        });
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': accounts[isIncrease
              ? ChartOfAccounts.otherIncomeCode
              : ChartOfAccounts.inventoryCode]!,
          'debit_minor': 0,
          'credit_minor': valueMinor,
        });
      }
    });
  }

  Future<int> setActive(int id, bool active) async {
    final db = await _db.database;
    final updated = await db.update(
      'products',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('Product not found: $id');
    }
    return updated;
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    final refs = await db.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM inventory_movements WHERE product_id = ?) +
        (SELECT COUNT(*) FROM sale_items WHERE product_id = ?) +
        (SELECT COUNT(*) FROM purchase_items WHERE product_id = ?) AS cnt
    ''', [id, id, id]);
    final count = (refs.first['cnt'] as int?) ?? 0;
    if (count > 0) {
      throw StateError('لا يمكن حذف الصنف لوجود حركات أو فواتير مرتبطة به');
    }
    final deleted =
        await db.delete('products', where: 'id = ?', whereArgs: [id]);
    if (deleted == 0) {
      throw StateError('Product not found: $id');
    }
  }

  void _validateProduct(Product product) {
    if (product.name.trim().isEmpty) {
      throw ArgumentError('Product name cannot be empty.');
    }
    if (product.groupId <= 0) {
      throw ArgumentError('Product groupId must be positive.');
    }
    if (product.lastCostMinor < 0 ||
        product.avgCostMinor < 0 ||
        product.sellPriceMinor < 0) {
      throw ArgumentError('Prices cannot be negative.');
    }
    if (product.stockMilli < 0) {
      throw ArgumentError('Initial stock cannot be negative.');
    }
  }
}
