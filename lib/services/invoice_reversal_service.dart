import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

class InvoiceReversalService {
  final AppDatabase _db;

  InvoiceReversalService({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  /// يلغي فاتورة مبيعات معتمدة (status -> void) ويعكس المخزون والصندوق والقيد.
  Future<void> voidSale(int saleId) async {
    await _db.transaction<void>((txn) async {
      final saleRows = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) {
        throw StateError('Sale invoice not found: $saleId');
      }

      final sale = saleRows.first;
      final status = sale['status'] as String;
      if (status == 'void') {
        throw StateError('Sale invoice #$saleId is already void.');
      }

      final invoiceNumber = sale['invoice_number'] as String;
      final paidMinor = (sale['paid_minor'] as int?) ?? 0;

      // التحقق من توفر رصيد الصندوق قبل عكس المقبوضات
      if (paidMinor > 0) {
        final balRows = await txn.rawQuery('''
          SELECT COALESCE(
            SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
            0
          ) AS balance_minor
          FROM cash_transactions
        ''');
        final balanceMinor = (balRows.first['balance_minor'] as int?) ?? 0;
        if (balanceMinor < paidMinor) {
          throw StateError(
            'Insufficient cash balance to void sale #$saleId: $balanceMinor < $paidMinor',
          );
        }
      }

      // 1) تحديث حالة الفاتورة إلى void
      await txn.update(
        'sales',
        {'status': 'void'},
        where: 'id = ? AND status = ?',
        whereArgs: [saleId, 'posted'],
      );

      // 2) إرجاع الكميات إلى المخزون وتسجيل حركة return
      final items = await txn.query(
        'sale_items',
        columns: ['id', 'product_id', 'qty_milli'],
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );

      for (final item in items) {
        final saleItemId = item['id'] as int;
        final productId = item['product_id'] as int;
        final qtyMilli = (item['qty_milli'] as int?) ?? 0;

        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli + ? WHERE id = ?',
          [qtyMilli, productId],
        );
        await txn.insert('inventory_movements', {
          'product_id': productId,
          'sale_item_id': saleItemId,
          'source': 'return',
          'qty_delta_milli': qtyMilli,
        });
      }

      // 3) تسجيل حركة صندوق عكسية إن وُجد مقبوض
      if (paidMinor > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'amount_minor': paidMinor,
          'description': 'عكس مقبوضات فاتورة مبيعات ملغاة $invoiceNumber',
        });
      }

      // 4) إنشاء قيد عكسي متوازن من القيد الأصلي
      await _postReversalJournal(
        txn,
        originalReference: 'SALE-$invoiceNumber',
        reversalReference: 'VOID-SALE-$invoiceNumber',
        description: 'قيد إلغاء فاتورة مبيعات $invoiceNumber',
      );
    });
  }

  /// يلغي فاتورة مشتريات معتمدة (status -> void) ويعكس المخزون والصندوق والقيد.
  Future<void> voidPurchase(int purchaseId) async {
    await _db.transaction<void>((txn) async {
      final purchaseRows = await txn.query(
        'purchases',
        where: 'id = ?',
        whereArgs: [purchaseId],
        limit: 1,
      );
      if (purchaseRows.isEmpty) {
        throw StateError('Purchase invoice not found: $purchaseId');
      }

      final purchase = purchaseRows.first;
      final status = purchase['status'] as String;
      if (status == 'void') {
        throw StateError('Purchase invoice #$purchaseId is already void.');
      }

      final invoiceNumber = purchase['invoice_number'] as String;
      final paidMinor = (purchase['paid_minor'] as int?) ?? 0;

      // 1) تحديث حالة الفاتورة إلى void
      await txn.update(
        'purchases',
        {'status': 'void'},
        where: 'id = ? AND status = ?',
        whereArgs: [purchaseId, 'posted'],
      );

      // 2) خصم الكميات من المخزون مع التحقق من عدم وجود سالب
      final items = await txn.query(
        'purchase_items',
        columns: ['id', 'product_id', 'qty_milli'],
        where: 'purchase_id = ?',
        whereArgs: [purchaseId],
      );

      for (final item in items) {
        final purchaseItemId = item['id'] as int;
        final productId = item['product_id'] as int;
        final qtyMilli = (item['qty_milli'] as int?) ?? 0;

        final updated = await txn.rawUpdate(
          '''
          UPDATE products
          SET stock_milli = stock_milli - ?
          WHERE id = ? AND stock_milli >= ?
          ''',
          [qtyMilli, productId, qtyMilli],
        );
        if (updated == 0) {
          throw StateError(
            'Cannot void purchase #$purchaseId: insufficient stock for product $productId',
          );
        }

        await txn.insert('inventory_movements', {
          'product_id': productId,
          'purchase_item_id': purchaseItemId,
          'source': 'return',
          'qty_delta_milli': -qtyMilli,
        });
      }

      // 3) تسجيل حركة صندوق عكسية إن وُجد مدفوع
      if (paidMinor > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'amount_minor': paidMinor,
          'description': 'عكس مدفوعات فاتورة مشتريات ملغاة $invoiceNumber',
        });
      }

      // 4) إنشاء قيد عكسي متوازن من القيد الأصلي
      await _postReversalJournal(
        txn,
        originalReference: 'PUR-$invoiceNumber',
        reversalReference: 'VOID-PUR-$invoiceNumber',
        description: 'قيد إلغاء فاتورة مشتريات $invoiceNumber',
      );
    });
  }

  Future<void> _postReversalJournal(
    Transaction txn, {
    required String originalReference,
    required String reversalReference,
    required String description,
  }) async {
    await ChartOfAccounts.ensureDefaults(txn);

    final entryRows = await txn.query(
      'journal_entries',
      columns: ['id'],
      where: 'reference = ?',
      whereArgs: [originalReference],
      limit: 1,
    );
    if (entryRows.isEmpty) return;

    final originalEntryId = entryRows.first['id'] as int;
    final originalLines = await txn.query(
      'journal_lines',
      columns: ['account_id', 'debit_minor', 'credit_minor'],
      where: 'entry_id = ?',
      whereArgs: [originalEntryId],
    );
    if (originalLines.isEmpty) return;

    final reversalEntryId = await txn.insert(
      'journal_entries',
      {
        'reference': reversalReference,
        'description': description,
      },
      conflictAlgorithm: ConflictAlgorithm.abort,
    );

    for (final line in originalLines) {
      await txn.insert('journal_lines', {
        'entry_id': reversalEntryId,
        'account_id': line['account_id'] as int,
        'debit_minor': (line['credit_minor'] as int?) ?? 0,
        'credit_minor': (line['debit_minor'] as int?) ?? 0,
      });
    }
  }
}
