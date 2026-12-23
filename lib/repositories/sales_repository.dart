import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

class SaleItemInput {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitPriceMinor;
  const SaleItemInput({
    required this.productId,
    required this.description,
    required this.qtyMilli,
    required this.unitPriceMinor,
  });
}

class SaleDraft {
  final String invoiceNumber;
  final int? customerId;
  final String partyType;
  final int? partyId;
  final String paymentMethod;
  final int discountMinor;
  final int paidMinor;
  final List<SaleItemInput> items;
  const SaleDraft({
    required this.invoiceNumber,
    this.customerId,
    this.partyType = 'customer',
    this.partyId,
    this.paymentMethod = 'cash',
    this.discountMinor = 0,
    this.paidMinor = 0,
    required this.items,
  });
}

class SalesRepository {
  final AppDatabase _db = AppDatabase.instance;

  Future<int> createSale(SaleDraft draft) async {
    if (draft.items.isEmpty) throw ArgumentError('الفاتورة بدون أصناف');
    return _db.transaction<int>((txn) async {
      // 1. فحص المخزون أولاً - قبل أي insert
      // لو فشل هنا، الترانزاكشن يتراجع كله، وما يبقى أي أثر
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
          throw StateError('المخزون غير كافٍ');
        }
      }

      // 2. الحسابات
      final subtotal = draft.items.fold<int>(
          0, (sum, i) => sum + (i.qtyMilli * i.unitPriceMinor ~/ 1000));
      final total = subtotal - draft.discountMinor;
      if (total < 0) throw ArgumentError('الخصم أكبر من الإجمالي');
      if (draft.paidMinor > total) throw ArgumentError('المدفوع أكبر من الإجمالي');

      final paidMinor = draft.paymentMethod == 'credit' ? draft.paidMinor : total;
      final effectivePartyId = draft.partyId ?? draft.customerId;

      // 3. insert الفاتورة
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

      // 4. الأصناف + المخزون + تكلفة البضاعة
      var totalCogs = 0;
      for (final item in draft.items) {
        final prod = (await txn.query('products',
            columns: ['buy_price_minor', 'name'],
            where: 'id = ?',
            whereArgs: [item.productId])).first;
        final costPerUnit = (prod['buy_price_minor'] as int?) ?? 0;
        final lineTotal = item.qtyMilli * item.unitPriceMinor ~/ 1000;
        final lineCogs = item.qtyMilli * costPerUnit ~/ 1000;
        totalCogs += lineCogs;

        final saleItemId = await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': item.productId,
          'description': item.description,
          'qty_milli': item.qtyMilli,
          'unit_price_minor': item.unitPriceMinor,
          'cost_minor_snapshot': costPerUnit,
          'line_total_minor': lineTotal,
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

      // 5. القيد المحاسبي - متوازن
      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'SALE-$saleId',
        'description': 'فاتورة بيع ${draft.invoiceNumber}',
      });

      Future<void> line(String code, int debit, int credit,
          {String? partyType, int? partyId}) async {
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

      // مدين: كاش / بنك / ذمم
      if (draft.paymentMethod == 'cash') {
        await line(ChartOfAccounts.cashCode, paidMinor, 0);
      } else if (draft.paymentMethod == 'bank') {
        await line(ChartOfAccounts.bankCode, paidMinor, 0);
      }
      final receivable = total - paidMinor;
      if (receivable > 0) {
        await line(ChartOfAccounts.accountsReceivableCode, receivable, 0,
            partyType: draft.partyType, partyId: effectivePartyId);
      }
      // مدين: الخصم
      if (draft.discountMinor > 0) {
        await line(ChartOfAccounts.salesDiscountCode, draft.discountMinor, 0);
      }
      // مدين: تكلفة البضاعة
      if (totalCogs > 0) {
        await line(ChartOfAccounts.cogsCode, totalCogs, 0);
      }
      // دائن: الإيراد
      await line(ChartOfAccounts.salesRevenueCode, 0, subtotal);
      // دائن: المخزون
      if (totalCogs > 0) {
        await line(ChartOfAccounts.inventoryCode, 0, totalCogs);
      }

      // 6. حركة الكاش - بس إذا نقدي / بنكي ومدفوع > 0
      if (paidMinor > 0 &&
          (draft.paymentMethod == 'cash' || draft.paymentMethod == 'bank')) {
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
    final db = await _db.database;
    final rows =
        await db.query('sales', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }
}
