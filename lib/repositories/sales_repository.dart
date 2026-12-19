import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/sale_invoice.dart';

class InsufficientStockException implements Exception {
  final int productId;
  final int requestedMilli;
  final int availableMilli;

  const InsufficientStockException({
    required this.productId,
    required this.requestedMilli,
    required this.availableMilli,
  });

  @override
  String toString() =>
      'Insufficient stock for product $productId: requested $requestedMilli, available $availableMilli';
}

class SalesRepository {
  final AppDatabase _db;

  SalesRepository({AppDatabase? database}) : _db = database ?? AppDatabase.instance;

  /// يعتمد فاتورة البيع داخل معاملة SQLite واحدة:
  /// الفاتورة، البنود، المخزون، حركات المخزون، الصندوق، والقيود المحاسبية.
  Future<PostedSaleResult> postSale(SaleInvoiceDraft draft) async {
    _validateDraft(draft);

    return _db.transaction<PostedSaleResult>((txn) async {
      // 1) التحقق من العميل (إن وُجد)
      if (draft.customerId != null) {
        final cust = await txn.query(
          'customers',
          columns: ['id', 'active'],
          where: 'id = ?',
          whereArgs: [draft.customerId],
          limit: 1,
        );
        if (cust.isEmpty) {
          throw StateError('Customer not found: ${draft.customerId}');
        }
        if ((cust.first['active'] as int?) != 1) {
          throw StateError('Customer is inactive: ${draft.customerId}');
        }
      }

      // 2) التحقق من الأصناف وتوفر المخزون وحساب الإجماليات
      int subtotalMinor = 0;
      int totalCogsMinor = 0;
      final preparedItems = <_PreparedSaleItem>[];

      for (final item in draft.items) {
        if (item.qtyMilli <= 0 || item.unitPriceMinor < 0) {
          throw ArgumentError('Invalid item quantity or price for product ${item.productId}');
        }

        final prodRows = await txn.query(
          'products',
          columns: ['id', 'name', 'buy_price_minor', 'stock_milli', 'active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (prodRows.isEmpty) {
          throw StateError('Product not found: ${item.productId}');
        }

        final prod = prodRows.first;
        if ((prod['active'] as int?) != 1) {
          throw StateError('Product is inactive: ${item.productId}');
        }

        final availableMilli = (prod['stock_milli'] as int?) ?? 0;
        if (availableMilli < item.qtyMilli) {
          throw InsufficientStockException(
            productId: item.productId,
            requestedMilli: item.qtyMilli,
            availableMilli: availableMilli,
          );
        }

        final buyPriceMinor = (prod['buy_price_minor'] as int?) ?? 0;
        final lineTotalMinor = item.lineTotalMinor;
        final lineCogsMinor = ((item.qtyMilli * buyPriceMinor) / 1000).round();

        subtotalMinor += lineTotalMinor;
        totalCogsMinor += lineCogsMinor;

        preparedItems.add(
          _PreparedSaleItem(
            productId: item.productId,
            description: item.description.trim().isEmpty
                ? (prod['name'] as String)
                : item.description.trim(),
            qtyMilli: item.qtyMilli,
            unitPriceMinor: item.unitPriceMinor,
            costSnapshotMinor: buyPriceMinor,
            lineTotalMinor: lineTotalMinor,
            lineCogsMinor: lineCogsMinor,
          ),
        );
      }

      final totalMinor = subtotalMinor - draft.discountMinor;
      if (totalMinor < 0) {
        throw ArgumentError('Discount cannot exceed subtotal.');
      }
      if (draft.paidMinor < 0 || draft.paidMinor > totalMinor) {
        throw ArgumentError('Paid amount must be between 0 and total.');
      }
      if (draft.customerId == null && draft.paidMinor != totalMinor) {
        throw ArgumentError('Credit sales require a customer.');
      }

      final receivableMinor = totalMinor - draft.paidMinor;

      // 3) إدراج رأس الفاتورة بحالة posted
      final saleId = await txn.insert(
        'sales',
        {
          'invoice_number': draft.invoiceNumber.trim(),
          'customer_id': draft.customerId,
          'status': 'posted',
          'subtotal_minor': subtotalMinor,
          'discount_minor': draft.discountMinor,
          'total_minor': totalMinor,
          'paid_minor': draft.paidMinor,
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      // 4) إدراج البنود وتحديث المخزون وتسجيل حركات المخزون
      for (final p in preparedItems) {
        final saleItemId = await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': p.productId,
          'description': p.description,
          'qty_milli': p.qtyMilli,
          'unit_price_minor': p.unitPriceMinor,
          'cost_minor_snapshot': p.costSnapshotMinor,
          'line_total_minor': p.lineTotalMinor,
        });

        final updatedStock = await txn.rawUpdate(
          '''
          UPDATE products
          SET stock_milli = stock_milli - ?
          WHERE id = ? AND stock_milli >= ?
          ''',
          [p.qtyMilli, p.productId, p.qtyMilli],
        );
        if (updatedStock == 0) {
          throw InsufficientStockException(
            productId: p.productId,
            requestedMilli: p.qtyMilli,
            availableMilli: 0,
          );
        }

        await txn.insert('inventory_movements', {
          'product_id': p.productId,
          'sale_item_id': saleItemId,
          'source': 'sale',
          'qty_delta_milli': -p.qtyMilli,
        });
      }

      // 5) تسجيل حركة الصندوق إن وُجد مقبوض نقدي
      if (draft.paidMinor > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'amount_minor': draft.paidMinor,
          'sale_id': saleId,
          'description': 'مقبوضات فاتورة مبيعات ${draft.invoiceNumber.trim()}',
        });
      }

      // 6) تهيئة الحسابات الأساسية وإنشاء القيد المحاسبي المتوازن
      final accountIds = await _ensureDefaultAccounts(txn);
      final entryId = await txn.insert(
        'journal_entries',
        {
          'reference': 'SALE-${draft.invoiceNumber.trim()}',
          'description': 'قيد اعتماد فاتورة مبيعات ${draft.invoiceNumber.trim()}',
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      final lines = <_JournalLineDraft>[
        if (draft.paidMinor > 0)
          _JournalLineDraft(accountId: accountIds['cash']!, debitMinor: draft.paidMinor),
        if (receivableMinor > 0)
          _JournalLineDraft(accountId: accountIds['ar']!, debitMinor: receivableMinor),
        if (draft.discountMinor > 0)
          _JournalLineDraft(accountId: accountIds['discount']!, debitMinor: draft.discountMinor),
        if (subtotalMinor > 0)
          _JournalLineDraft(accountId: accountIds['sales']!, creditMinor: subtotalMinor),
        if (totalCogsMinor > 0) ...[
          _JournalLineDraft(accountId: accountIds['cogs']!, debitMinor: totalCogsMinor),
          _JournalLineDraft(accountId: accountIds['inventory']!, creditMinor: totalCogsMinor),
        ],
      ];

      final totalDebit = lines.fold<int>(0, (sum, l) => sum + l.debitMinor);
      final totalCredit = lines.fold<int>(0, (sum, l) => sum + l.creditMinor);
      if (totalDebit != totalCredit) {
        throw StateError('Unbalanced journal entry: debit=$totalDebit, credit=$totalCredit');
      }

      for (final line in lines) {
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': line.accountId,
          'debit_minor': line.debitMinor,
          'credit_minor': line.creditMinor,
        });
      }

      return PostedSaleResult(
        saleId: saleId,
        journalEntryId: entryId,
        subtotalMinor: subtotalMinor,
        discountMinor: draft.discountMinor,
        totalMinor: totalMinor,
        paidMinor: draft.paidMinor,
      );
    });
  }

  void _validateDraft(SaleInvoiceDraft draft) {
    if (draft.invoiceNumber.trim().isEmpty) {
      throw ArgumentError('Invoice number is required.');
    }
    if (draft.items.isEmpty) {
      throw ArgumentError('Sale invoice must have at least one item.');
    }
    if (draft.discountMinor < 0) {
      throw ArgumentError('Discount cannot be negative.');
    }
  }

  Future<Map<String, int>> _ensureDefaultAccounts(Transaction txn) async {
    const defaults = [
      ('1010', 'الصندوق', 'asset', 'cash'),
      ('1120', 'العملاء', 'asset', 'ar'),
      ('1200', 'المخزون', 'asset', 'inventory'),
      ('4010', 'إيرادات المبيعات', 'income', 'sales'),
      ('5010', 'تكلفة البضاعة المباعة', 'expense', 'cogs'),
      ('5020', 'خصم مسموح به', 'expense', 'discount'),
    ];

    final map = <String, int>{};
    for (final (code, name, type, key) in defaults) {
      await txn.insert(
        'accounts',
        {'code': code, 'name': name, 'account_type': type},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final rows = await txn.query(
        'accounts',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: [code],
        limit: 1,
      );
      map[key] = rows.first['id'] as int;
    }
    return map;
  }
}

class _PreparedSaleItem {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitPriceMinor;
  final int costSnapshotMinor;
  final int lineTotalMinor;
  final int lineCogsMinor;

  const _PreparedSaleItem({
    required this.productId,
    required this.description,
    required this.qtyMilli,
    required this.unitPriceMinor,
    required this.costSnapshotMinor,
    required this.lineTotalMinor,
    required this.lineCogsMinor,
  });
}

class _JournalLineDraft {
  final int accountId;
  final int debitMinor;
  final int creditMinor;

  const _JournalLineDraft({
    required this.accountId,
    this.debitMinor = 0,
    this.creditMinor = 0,
  });
}
