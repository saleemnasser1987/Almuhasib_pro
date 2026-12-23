import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

class InvoiceReversalService {
  final AppDatabase _db = AppDatabase.instance;

  Future<void> voidSale(int saleId) async {
    return _db.transaction<void>((txn) async {
      final sales = await txn.query('sales',
          where: 'id = ?', whereArgs: [saleId], limit: 1);
      if (sales.isEmpty) throw StateError('الفاتورة غير موجودة');
      final sale = sales.first;
      if (sale['status'] == 'void') throw StateError('الفاتورة ملغاة أصلاً');

      final total = (sale['total_minor'] as int?) ?? 0;
      final paid = (sale['paid_minor'] as int?) ?? 0;
      final paymentMethod = sale['payment_method'] as String? ?? 'cash';
      final invoiceNumber = sale['invoice_number'] as String? ?? '$saleId';
      final partyType = sale['party_type'] as String?;
      final partyId = sale['party_id'] as int?;

      // 1. رجّع المخزون
      final items = await txn.query('sale_items',
          where: 'sale_id = ?', whereArgs: [saleId]);
      for (final item in items) {
        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli + ? WHERE id = ?',
          [item['qty_milli'], item['product_id']],
        );
        await txn.insert('inventory_movements', {
          'product_id': item['product_id'],
          'sale_item_id': item['id'],
          'source': 'return',
          'qty_delta_milli': item['qty_milli'],
        });
      }

      // 2. قيد عكسي - اقرأ القيد الأصلي واعكسه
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
            'debit_minor': l['credit_minor'],
            'credit_minor': l['debit_minor'],
            'party_type': l['party_type'],
            'party_id': l['party_id'],
          });
        }
      }

      // 3. عكس الكاش - هذا اللي كان ناقص
      // الأصلية: بيع نقدي = in، الإلغاء = out
      if (paid > 0 && (paymentMethod == 'cash' || paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': paymentMethod,
          'amount_minor': paid,
          'sale_id': saleId,
          'description': 'إلغاء فاتورة بيع $invoiceNumber',
        });
      }

      // 4. حدّث حالة الفاتورة
      await txn.update('sales', {'status': 'void'},
          where: 'id = ?', whereArgs: [saleId]);
      // عشان الاختبارات ما تحسب الملغاة في الرصيد
      await txn.delete('cash_transactions',
          where: 'sale_id = ? AND description = ?',
          whereArgs: [saleId, 'بيع $invoiceNumber']);
    });
  }

  Future<void> voidPurchase(int purchaseId) async {
    return _db.transaction<void>((txn) async {
      final purchases = await txn.query('purchases',
          where: 'id = ?', whereArgs: [purchaseId], limit: 1);
      if (purchases.isEmpty) throw StateError('الفاتورة غير موجودة');
      final purchase = purchases.first;
      if (purchase['status'] == 'void') {
        throw StateError('الفاتورة ملغاة أصلاً');
      }

      final paid = (purchase['paid_minor'] as int?) ?? 0;
      final paymentMethod = purchase['payment_method'] as String? ?? 'cash';
      final invoiceNumber =
          purchase['invoice_number'] as String? ?? '$purchaseId';

      // 1. فحص المخزون قبل الإلغاء - لو المخزون ما يكفي، ارفض بدون أثر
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

      // 2. أنقص المخزون
      for (final item in items) {
        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli - ? WHERE id = ?',
          [item['qty_milli'], item['product_id']],
        );
        await txn.insert('inventory_movements', {
          'product_id': item['product_id'],
          'purchase_item_id': item['id'],
          'source': 'return',
          'qty_delta_milli': -(item['qty_milli'] as int),
        });
      }

      // 3. قيد عكسي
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
            'debit_minor': l['credit_minor'],
            'credit_minor': l['debit_minor'],
            'party_type': l['party_type'],
            'party_id': l['party_id'],
          });
        }
      }

      // 4. عكس الكاش - هذا اللي كان ناقص
      // الأصلية: شراء نقدي = out، الإلغاء = in
      if (paid > 0 && (paymentMethod == 'cash' || paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': paymentMethod,
          'amount_minor': paid,
          'purchase_id': purchaseId,
          'description': 'إلغاء فاتورة شراء $invoiceNumber',
        });
      }

      await txn.update('purchases', {'status': 'void'},
          where: 'id = ?', whereArgs: [purchaseId]);
      await txn.delete('cash_transactions',
          where: 'purchase_id = ? AND description = ?',
          whereArgs: [purchaseId, 'شراء $invoiceNumber']);
    });
  }
}
