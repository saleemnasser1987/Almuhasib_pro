import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/sale_invoice.dart';

export '../models/sale_invoice.dart' show SaleItemInput, SaleInvoiceInput, InsufficientStockException;

class SalesRepository {
  final Database? _database;
  final AppDatabase? _appDb;

  SalesRepository({Database? database, AppDatabase? appDatabase})
      : _database = database,
        _appDb = appDatabase;

  Future<Database> get _db async {
    final db = _database;
    if (db != null) return db;
    final appDb = _appDb;
    if (appDb != null) return appDb.database;
    return AppDatabase.instance.database;
  }

  Future<int> postSale(SaleInvoiceInput draft) => createSale(draft);

  Future<int> createSale(SaleInvoiceInput draft) async {
    if (draft.items.isEmpty) throw ArgumentError('الفاتورة بدون أصناف');
    final db = await _db;
    return db.transaction<int>((txn) async {
      for (final item in draft.items) {
        final rows = await txn.query(
          'products',
          columns: ['stock_milli', 'buy_price_minor'],
          where: 'id = ?',
          whereArgs: [item.productId],
        );
        if (rows.isEmpty) throw StateError('المنتج غير موجود');
        final stock = (rows.first['stock_milli'] as int?) ?? 0;
        if (stock < item.qtyMilli) {
          throw InsufficientStockException(
            'المخزون غير كافٍ للصنف #${item.productId}',
            item.productId,
            item.qtyMilli,
            stock,
          );
        }
      }

      final subtotal = draft.items.fold<int>(0, (s, i) => s + i.lineTotalMinor);
      final total = subtotal - draft.discountMinor;
      if (total < 0) throw ArgumentError('الخصم أكبر من الإجمالي');
      final paidMinor = draft.paymentMethod == 'credit' ? draft.paidMinor : total;
      final effectivePartyId = draft.partyId ?? draft.customerId;

      final saleId = await txn.insert('sales', {
        'invoice_number': draft.invoiceNumber,
        'customer_id': draft.customerId,
        'party_type': draft.partyType,
        'party_id': effectivePartyId,
        'payment_method': draft.paymentMethod,
        'status': 'posted',
        'subtotal_minor': subtotal,
        'discount_minor': draft.discountMinor,
        'total_minor': total,
        'paid_minor': paidMinor,
      });

      var totalCogs = 0;
      for (final item in draft.items) {
        final prod = (await txn.query(
          'products',
          columns: ['buy_price_minor'],
          where: 'id = ?',
          whereArgs: [item.productId],
        ))
            .first;
        final costPerUnit = (prod['buy_price_minor'] as int?) ?? 0;
        final lineCogs = item.qtyMilli * costPerUnit ~/ 1000;
        totalCogs += lineCogs;
        final saleItemId = await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': item.productId,
          'description': item.description,
          'qty_milli': item.qtyMilli,
          'unit_price_minor': item.unitPriceMinor,
          'cost_minor_snapshot': costPerUnit,
          'line_total_minor': item.lineTotalMinor,
        });
        await txn.insert('inventory_movements', {
          'product_id': item.productId,
          'sale_item_id': saleItemId,
          'source': 'sale',
          'qty_delta_milli': -item.qtyMilli,
        });
        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli - ? WHERE id = ?',
          [item.qtyMilli, item.productId],
        );
      }

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'SALE-$saleId',
        'description': 'فاتورة بيع ${draft.invoiceNumber}',
      });
      Future<void> line(String code, int debit, int credit, {String? partyType, int? partyId}) async {
        if (debit == 0 && credit == 0) return;
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': accounts[code]!,
          'debit_minor': debit,
          'credit_minor': credit,
          'party_type': partyType,
          'party_id': partyId,
        });
      }

      if (draft.paymentMethod == 'cash') {
        await line(ChartOfAccounts.cashCode, paidMinor, 0);
      } else if (draft.paymentMethod == 'bank') {
        await line(ChartOfAccounts.bankCode, paidMinor, 0);
      }
      final receivable = total - paidMinor;
      if (receivable > 0) {
        await line(
          ChartOfAccounts.accountsReceivableCode,
          receivable,
          0,
          partyType: draft.partyType,
          partyId: effectivePartyId,
        );
      }
      if (draft.discountMinor > 0) {
        await line(ChartOfAccounts.salesDiscountCode, draft.discountMinor, 0);
      }
      if (totalCogs > 0) {
        await line(ChartOfAccounts.cogsCode, totalCogs, 0);
      }
      await line(ChartOfAccounts.salesRevenueCode, 0, subtotal);
      if (totalCogs > 0) {
        await line(ChartOfAccounts.inventoryCode, 0, totalCogs);
      }

      if (paidMinor > 0 && (draft.paymentMethod == 'cash' || draft.paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': draft.paymentMethod,
          'amount_minor': paidMinor,
          'sale_id': saleId,
          'description': 'بيع ${draft.invoiceNumber}',
        });
      }
      return saleId;
    });
  }

  Future<Map<String, dynamic>?> getById(int id) async {
    final db = await _db;
    final rows = await db.query('sales', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }
}
