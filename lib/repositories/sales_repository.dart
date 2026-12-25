import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/sale_invoice.dart';

export '../models/sale_invoice.dart'
    show SaleItemInput, SaleInvoiceInput, InsufficientStockException;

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
    draft.validate();
    final db = await _db;

    return db.transaction<int>((txn) async {
      final productCosts = <int, int>{};

      for (final item in draft.items) {
        final rows = await txn.query(
          'products',
          columns: ['stock_milli', 'avg_cost_minor', 'last_cost_minor', 'active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('المنتج غير موجود: ${item.productId}');
        }
        final row = rows.first;
        if (((row['active'] as int?) ?? 1) != 1) {
          throw StateError('الصنف غير نشط: ${item.productId}');
        }
        final stock = (row['stock_milli'] as int?) ?? 0;
        if (stock < item.qtyMilli) {
          throw InsufficientStockException(
            'المخزون غير كافٍ للصنف #${item.productId}',
            item.productId,
            item.qtyMilli,
            stock,
          );
        }
        final avgCost = (row['avg_cost_minor'] as int?) ?? 0;
        final lastCost = (row['last_cost_minor'] as int?) ?? 0;
        productCosts[item.productId] = avgCost > 0 ? avgCost : lastCost;
      }

      if (draft.partyId != null) {
        final table = _partyTable(draft.partyType);
        final partyRows = await txn.query(
          table,
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [draft.partyId],
          limit: 1,
        );
        if (partyRows.isEmpty) {
          throw StateError('الطرف غير موجود في ${draft.partyType}: ${draft.partyId}');
        }
      }

      final subtotal = draft.subtotalMinor;
      final total = draft.totalMinor;
      final paidMinor = draft.paidMinor;

      final effectiveCashMethodEarly = draft.paymentMethod == 'credit'
          ? draft.partialPaymentMethod
          : draft.paymentMethod;

      if (paidMinor > 0 &&
          (effectiveCashMethodEarly == 'cash' ||
              effectiveCashMethodEarly == 'bank') &&
          draft.accountId == null) {
        throw ArgumentError('لازم تختار البنك أو الصندوق لحفظ الفاتورة');
      }

      if (draft.accountId != null) {
        final accRows = await txn.query(
          'accounts',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [draft.accountId],
          limit: 1,
        );
        if (accRows.isEmpty) {
          throw StateError('البنك / الصندوق المختار غير موجود');
        }
      }

      var invoiceNumber = draft.invoiceNumber.trim();
      if (invoiceNumber.isEmpty) {
        final seqRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM sales',
        );
        final nextId = (seqRows.first['next_id'] as int?) ?? 1;
        invoiceNumber = 'INV-${nextId.toString().padLeft(6, '0')}';
      }

      final saleId = await txn.insert('sales', {
        'invoice_number': invoiceNumber,
        'party_type': draft.partyType,
        'party_id': draft.partyId,
        'payment_method': draft.paymentMethod,
        'status': 'posted',
        'subtotal_minor': subtotal,
        'discount_minor': draft.discountMinor,
        'total_minor': total,
        'paid_minor': paidMinor,
        'account_id': draft.accountId,
      });

      var totalCogs = 0;
      for (final item in draft.items) {
        final costPerUnit = productCosts[item.productId] ?? 0;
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
        'description': 'فاتورة بيع $invoiceNumber',
      });

      Future<void> line(
        String code,
        int debit,
        int credit, {
        String? partyType,
        int? partyId,
      }) async {
        if (debit == 0 && credit == 0) return;
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': accounts[code]!,
          'party_type': partyType,
          'party_id': partyId,
          'debit_minor': debit,
          'credit_minor': credit,
        });
      }

      final effectiveCashMethod = effectiveCashMethodEarly;

      if (paidMinor > 0) {
        if (draft.accountId != null) {
          await txn.insert('journal_lines', {
            'entry_id': entryId,
            'account_id': draft.accountId,
            'party_type': draft.partyType,
            'party_id': draft.partyId,
            'debit_minor': paidMinor,
            'credit_minor': 0,
          });
        } else {
          final cashCode = effectiveCashMethod == 'bank'
              ? ChartOfAccounts.bankCode
              : ChartOfAccounts.cashCode;
          await line(cashCode, paidMinor, 0);
        }

        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': effectiveCashMethod,
          'amount_minor': paidMinor,
          'sale_id': saleId,
          'account_id': draft.accountId,
          'description': 'بيع $invoiceNumber',
        });

        if (draft.paymentMethod == 'credit' && draft.partyId != null) {
          await txn.insert('vouchers', {
            'voucher_number': 'RCV-SALE-$saleId',
            'voucher_type': 'receipt',
            'party_type': draft.partyType,
            'party_id': draft.partyId,
            'sale_id': saleId,
            'payment_method': effectiveCashMethod,
            'amount_minor': paidMinor,
            'account_id': draft.accountId,
            'description': 'دفعة جزئية لفاتورة بيع $invoiceNumber',
          });
        }
      }

      final receivable = total - paidMinor;
      if (receivable > 0) {
        await line(
          ChartOfAccounts.accountsReceivableCode,
          receivable,
          0,
          partyType: draft.partyType,
          partyId: draft.partyId,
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

      return saleId;
    });
  }

  Future<Map<String, dynamic>?> getById(int id) async {
    final db = await _db;
    final rows =
        await db.query('sales', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  String _partyTable(String partyType) {
    switch (partyType) {
      case 'supplier':
        return 'suppliers';
      case 'employee':
        return 'employees';
      default:
        return 'customers';
    }
  }
}
