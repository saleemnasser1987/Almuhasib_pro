import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/purchase_invoice.dart';

export '../models/purchase_invoice.dart'
    show PurchaseItemInput, PurchaseInvoiceInput;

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
    draft.validate();
    final db = await _db;

    return db.transaction<int>((txn) async {
      final productStates = <int, (int stockMilli, int avgCostMinor)>{};

      for (final item in draft.items) {
        final rows = await txn.query(
          'products',
          columns: ['stock_milli', 'avg_cost_minor', 'active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('الصنف غير موجود: ${item.productId}');
        }
        final row = rows.first;
        if (((row['active'] as int?) ?? 1) != 1) {
          throw StateError('الصنف غير نشط: ${item.productId}');
        }
        productStates[item.productId] = (
          (row['stock_milli'] as int?) ?? 0,
          (row['avg_cost_minor'] as int?) ?? 0,
        );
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
          'SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM purchases',
        );
        final nextId = (seqRows.first['next_id'] as int?) ?? 1;
        invoiceNumber = 'PUR-${nextId.toString().padLeft(6, '0')}';
      }

      final purchaseId = await txn.insert('purchases', {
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

        final (oldStock, oldAvg) = productStates[item.productId]!;
        final newStock = oldStock + item.qtyMilli;
        final newAvg = newStock > 0
            ? ((oldStock * oldAvg) + (item.qtyMilli * item.unitCostMinor)) ~/
                newStock
            : item.unitCostMinor;

        await txn.update(
          'products',
          {
            'stock_milli': newStock,
            'last_cost_minor': item.unitCostMinor,
            'avg_cost_minor': newAvg,
          },
          where: 'id = ?',
          whereArgs: [item.productId],
        );
      }

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'PUR-$purchaseId',
        'description': 'فاتورة شراء $invoiceNumber',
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

      await line(ChartOfAccounts.inventoryCode, subtotal, 0);

      final effectiveCashMethod = effectiveCashMethodEarly;

      if (paidMinor > 0) {
        if (draft.accountId != null) {
          await txn.insert('journal_lines', {
            'entry_id': entryId,
            'account_id': draft.accountId,
            'party_type': draft.partyType,
            'party_id': draft.partyId,
            'debit_minor': 0,
            'credit_minor': paidMinor,
          });
        } else {
          final payCode = effectiveCashMethod == 'bank'
              ? ChartOfAccounts.bankCode
              : ChartOfAccounts.cashCode;
          await line(payCode, 0, paidMinor);
        }

        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': effectiveCashMethod,
          'amount_minor': paidMinor,
          'purchase_id': purchaseId,
          'account_id': draft.accountId,
          'description': 'شراء $invoiceNumber',
        });

        if (draft.paymentMethod == 'credit' && draft.partyId != null) {
          await txn.insert('vouchers', {
            'voucher_number': 'PAY-PUR-$purchaseId',
            'voucher_type': 'payment',
            'party_type': draft.partyType,
            'party_id': draft.partyId,
            'purchase_id': purchaseId,
            'payment_method': effectiveCashMethod,
            'amount_minor': paidMinor,
            'account_id': draft.accountId,
            'description': 'دفعة جزئية لفاتورة شراء $invoiceNumber',
          });
        }
      }

      final payable = total - paidMinor;
      if (payable > 0) {
        await line(
          ChartOfAccounts.accountsPayableCode,
          0,
          payable,
          partyType: draft.partyType,
          partyId: draft.partyId,
        );
      }

      if (draft.discountMinor > 0) {
        await line(ChartOfAccounts.purchaseDiscountCode, 0, draft.discountMinor);
      }

      return purchaseId;
    });
  }

  Future<Map<String, dynamic>?> getById(int id) async {
    final db = await _db;
    final rows = await db.query(
      'purchases',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }

  String _partyTable(String partyType) {
    switch (partyType) {
      case 'customer':
        return 'customers';
      case 'employee':
        return 'employees';
      default:
        return 'suppliers';
    }
  }
}
