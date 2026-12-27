import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

class InvoiceReversalService {
  final Database? _database;
  final AppDatabase? _appDb;
  InvoiceReversalService({Database? database, AppDatabase? appDatabase})
      : _database = database,
        _appDb = appDatabase;

  Future<Database> get _db async {
    final db = _database;
    if (db != null) return db;
    final appDb = _appDb;
    if (appDb != null) return appDb.database;
    return AppDatabase.instance.database;
  }

  Future<void> voidSale(int saleId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final sales = await txn.query('sales',
          where: 'id = ?', whereArgs: [saleId], limit: 1);
      if (sales.isEmpty) throw StateError('الفاتورة غير موجودة');
      final sale = sales.first;
      if (sale['status'] == 'void') throw StateError('الفاتورة ملغاة أصلاً');
      final returns = await txn.query('sale_returns',
          where: 'sale_id = ?', whereArgs: [saleId], limit: 1);
      if (returns.isNotEmpty) {
        throw StateError('لا يمكن إلغاء فاتورة عليها مرتجعات');
      }
      final paid = (sale['paid_minor'] as int?) ?? 0;
      final paymentMethod = sale['payment_method'] as String? ?? 'cash';
      final invoiceNumber = sale['invoice_number'] as String? ?? '$saleId';
      final originalAccountId = sale['account_id'] as int?;

      final items = await txn.query('sale_items',
          where: 'sale_id = ?', whereArgs: [saleId]);
      for (final item in items) {
        await txn.rawUpdate(
            'UPDATE products SET stock_milli = stock_milli + ? WHERE id = ?',
            [item['qty_milli'], item['product_id']]);
        await txn.insert('inventory_movements', {
          'product_id': item['product_id'],
          'sale_item_id': item['id'],
          'source': 'return',
          'qty_delta_milli': item['qty_milli'],
        });
      }

      final entries = await txn.query('journal_entries',
          where: 'reference = ?', whereArgs: ['SALE-$saleId'], limit: 1);
      if (entries.isNotEmpty) {
        final entryId = entries.first['id'] as int;
        final lines = await txn.query('journal_lines',
            where: 'entry_id = ?', whereArgs: [entryId]);
        final reversalId = await txn.insert('journal_entries', {
          'reference': 'VOID-SALE-$saleId',
          'description': 'إلغاء فاتورة بيع $invoiceNumber',
        });
        for (final l in lines) {
          await txn.insert('journal_lines', {
            'entry_id': reversalId,
            'account_id': l['account_id'],
            'party_type': l['party_type'],
            'party_id': l['party_id'],
            'debit_minor': l['credit_minor'],
            'credit_minor': l['debit_minor'],
          });
        }
      }

      if (paid > 0 && (paymentMethod == 'cash' || paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': paymentMethod,
          'amount_minor': paid,
          'sale_id': saleId,
          'account_id': originalAccountId,
          'description': 'إلغاء فاتورة بيع $invoiceNumber',
        });
      }
      await txn.update('sales', {'status': 'void'},
          where: 'id = ?', whereArgs: [saleId]);
    });
  }

  Future<void> voidPurchase(int purchaseId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final purchases = await txn.query('purchases',
          where: 'id = ?', whereArgs: [purchaseId], limit: 1);
      if (purchases.isEmpty) throw StateError('الفاتورة غير موجودة');
      final purchase = purchases.first;
      final returns = await txn.query('purchase_returns',
          where: 'purchase_id = ?', whereArgs: [purchaseId], limit: 1);
      if (returns.isNotEmpty) {
        throw StateError('لا يمكن إلغاء فاتورة عليها مرتجعات');
      }
      if (purchase['status'] == 'void') {
        throw StateError('الفاتورة ملغاة أصلاً');
      }
      final paid = (purchase['paid_minor'] as int?) ?? 0;
      final paymentMethod = purchase['payment_method'] as String? ?? 'cash';
      final invoiceNumber =
          purchase['invoice_number'] as String? ?? '$purchaseId';
      final originalAccountId = purchase['account_id'] as int?;

      final items = await txn.query('purchase_items',
          where: 'purchase_id = ?', whereArgs: [purchaseId]);
      for (final item in items) {
        final prod = (await txn.query('products',
            columns: ['stock_milli'],
            where: 'id = ?',
            whereArgs: [item['product_id']])).first;
        final stock = (prod['stock_milli'] as int?) ?? 0;
        if (stock < (item['qty_milli'] as int? ?? 0)) {
          throw StateError('المخزون غير كافٍ لإلغاء الشراء');
        }
      }
      for (final item in items) {
        await txn.rawUpdate(
            'UPDATE products SET stock_milli = stock_milli - ? WHERE id = ?',
            [item['qty_milli'], item['product_id']]);
        await txn.insert('inventory_movements', {
          'product_id': item['product_id'],
          'purchase_item_id': item['id'],
          'source': 'return',
          'qty_delta_milli': -(item['qty_milli'] as int),
        });
      }

      final entries = await txn.query('journal_entries',
          where: 'reference = ?', whereArgs: ['PUR-$purchaseId'], limit: 1);
      if (entries.isNotEmpty) {
        final entryId = entries.first['id'] as int;
        final lines = await txn.query('journal_lines',
            where: 'entry_id = ?', whereArgs: [entryId]);
        final reversalId = await txn.insert('journal_entries', {
          'reference': 'VOID-PUR-$purchaseId',
          'description': 'إلغاء فاتورة شراء $invoiceNumber',
        });
        for (final l in lines) {
          await txn.insert('journal_lines', {
            'entry_id': reversalId,
            'account_id': l['account_id'],
            'party_type': l['party_type'],
            'party_id': l['party_id'],
            'debit_minor': l['credit_minor'],
            'credit_minor': l['debit_minor'],
          });
        }
      }

      if (paid > 0 && (paymentMethod == 'cash' || paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': paymentMethod,
          'amount_minor': paid,
          'purchase_id': purchaseId,
          'account_id': originalAccountId,
          'description': 'إلغاء فاتورة شراء $invoiceNumber',
        });
      }
      await txn.update('purchases', {'status': 'void'},
          where: 'id = ?', whereArgs: [purchaseId]);
    });
  }
}
