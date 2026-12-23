import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/purchase_invoice.dart';

export '../models/purchase_invoice.dart' show PurchaseItemInput, PurchaseInvoiceInput;

class PurchasesRepository {
  final Database? _database;
  final AppDatabase? _appDb;
  PurchasesRepository({Database? database, AppDatabase? appDatabase})
      : _database = database,
        _appDb = appDatabase;

  Future<Database> get _db async {
    final db = _database;
    if (db != null) return db;
    final appDb = _appDb;
    if (appDb != null) return appDb.database;
    return AppDatabase.instance.database;
  }

  Future<int> postPurchase(PurchaseInvoiceInput draft) => createPurchase(draft);

  Future<int> createPurchase(PurchaseInvoiceInput draft) async {
    if (draft.items.isEmpty) throw ArgumentError('الفاتورة بدون أصناف');
    final db = await _db;
    return db.transaction<int>((txn) async {
      final subtotal = draft.items.fold<int>(0, (s, i) => s + i.lineTotalMinor);
      final total = subtotal - draft.discountMinor;
      if (total < 0) throw ArgumentError('الخصم أكبر من الإجمالي');
      final paidMinor = draft.paymentMethod == 'credit' ? draft.paidMinor : total;
      final effectivePartyId = draft.partyId ?? draft.supplierId;

      final purchaseId = await txn.insert('purchases', {
        'invoice_number': draft.invoiceNumber,
        'supplier_id': draft.supplierId,
        'party_type': draft.partyType,
        'party_id': effectivePartyId,
        'payment_method': draft.paymentMethod,
        'status': 'posted',
        'subtotal_minor': subtotal,
        'discount_minor': draft.discountMinor,
        'total_minor': total,
        'paid_minor': paidMinor,
      });

      for (final item in draft.items) {
        final purchaseItemId = await txn.insert('purchase_items', {
          'purchase_id': purchaseId,
          'product_id': item.productId,
          'description': item.description,
          'qty_milli': item.qtyMilli,
          'unit_cost_minor': item.unitCostMinor,
          'line_total_minor': item.lineTotalMinor,
        });
        await txn.insert('inventory_movements', {
          'product_id': item.productId,
          'purchase_item_id': purchaseItemId,
          'source': 'purchase',
          'qty_delta_milli': item.qtyMilli,
        });
        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli + ?, buy_price_minor = ? WHERE id = ?',
          [item.qtyMilli, item.unitCostMinor, item.productId],
        );
      }

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'PUR-$purchaseId',
        'description': 'فاتورة شراء ${draft.invoiceNumber}',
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

      await line(ChartOfAccounts.inventoryCode, subtotal, 0);
      if (paidMinor > 0) {
        final payCode = draft.paymentMethod == 'bank'
            ? ChartOfAccounts.bankCode
            : ChartOfAccounts.cashCode;
        await line(payCode, 0, paidMinor);
      }
      final payable = total - paidMinor;
      if (payable > 0) {
        await line(
          ChartOfAccounts.accountsPayableCode,
          0,
          payable,
          partyType: draft.partyType,
          partyId: effectivePartyId,
        );
      }
      if (draft.discountMinor > 0) {
        await line(ChartOfAccounts.salesDiscountCode, 0, draft.discountMinor);
      }
      if (paidMinor > 0 && (draft.paymentMethod == 'cash' || draft.paymentMethod == 'bank')) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': draft.paymentMethod,
          'amount_minor': paidMinor,
          'purchase_id': purchaseId,
          'description': 'شراء ${draft.invoiceNumber}',
        });
      }
      return purchaseId;
    });
  }

  Future<Map<String, dynamic>?> getById(int id) async {
    final db = await _db;
    final rows = await db.query('purchases', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }
}
