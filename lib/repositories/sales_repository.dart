import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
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
      'Insufficient stock for product \$productId: requested \$requestedMilli, available \$availableMilli';
}

class SalesRepository {
  final AppDatabase _db;

  SalesRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  Future<PostedSaleResult> postSale(SaleInvoiceDraft draft) async {
    _validateDraft(draft);

    return _db.transaction<PostedSaleResult>((txn) async {
      final partyType = draft.partyType;
      final partyId = draft.partyId ?? draft.customerId;
      final paymentMethod = draft.paymentMethod;

      if (partyId != null) {
        final table = switch (partyType) {
          'supplier' => 'suppliers',
          'employee' => 'employees',
          _ => 'customers',
        };
        final rows = await txn.query(
          table,
          columns: ['id', 'active'],
          where: 'id = ?',
          whereArgs: [partyId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('\$table not found: \$partyId');
        }
        if ((rows.first['active'] as int?) != 1) {
          throw StateError('\$table is inactive: \$partyId');
        }
      }

      int subtotalMinor = 0;
      int totalCogsMinor = 0;
      final preparedItems = <_PreparedSaleItem>[];

      for (final item in draft.items) {
        if (item.qtyMilli <= 0 || item.unitPriceMinor < 0) {
          throw ArgumentError(
            'Invalid item quantity or price for product \${item.productId}',
          );
        }

        final prodRows = await txn.query(
          'products',
          columns: ['id', 'name', 'buy_price_minor', 'stock_milli', 'active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (prodRows.isEmpty) {
          throw StateError('Product not found: \${item.productId}');
        }

        final prod = prodRows.first;
        if ((prod['active'] as int?) != 1) {
          throw StateError('Product is inactive: \${item.productId}');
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
      if (partyId == null && draft.paidMinor != totalMinor) {
        throw ArgumentError('Credit sales require a party account.');
      }

      final receivableMinor = totalMinor - draft.paidMinor;
      final customerFk = partyType == 'customer' ? partyId : draft.customerId;

      final saleId = await txn.insert(
        'sales',
        {
          'invoice_number': draft.invoiceNumber.trim(),
          'customer_id': customerFk,
          'party_type': partyType,
          'party_id': partyId,
          'payment_method': paymentMethod,
          'status': 'posted',
          'subtotal_minor': subtotalMinor,
          'discount_minor': draft.discountMinor,
          'total_minor': totalMinor,
          'paid_minor': draft.paidMinor,
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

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
          'UPDATE products SET stock_milli = stock_milli - ? WHERE id = ? AND stock_milli >= ?',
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

      final effectiveMethod = paymentMethod == 'credit'
          ? (draft.partialPaymentMethod == 'bank' ? 'bank' : 'cash')
          : (paymentMethod == 'bank' ? 'bank' : 'cash');

      if (draft.paidMinor > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': effectiveMethod,
          'amount_minor': draft.paidMinor,
          'sale_id': saleId,
          'description': 'مقبوضات فاتورة مبيعات \${draft.invoiceNumber.trim()} (\$effectiveMethod)',
        });
      }

      final accountsByCode = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert(
        'journal_entries',
        {
          'reference': 'SALE-\${draft.invoiceNumber.trim()}',
          'description': 'قيد اعتماد فاتورة مبيعات \${draft.invoiceNumber.trim()}',
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      final collectionAccountCode = effectiveMethod == 'bank'
          ? ChartOfAccounts.bankCode
          : ChartOfAccounts.cashCode;
      final receivableAccountCode = switch (partyType) {
        'employee' => ChartOfAccounts.employeeReceivableCode,
        'supplier' => ChartOfAccounts.accountsPayableCode,
        _ => ChartOfAccounts.accountsReceivableCode,
      };

      final lines = <_JournalLineDraft>[
        if (draft.paidMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[collectionAccountCode]!,
            debitMinor: draft.paidMinor,
          ),
        if (receivableMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[receivableAccountCode]!,
            debitMinor: receivableMinor,
          ),
        if (draft.discountMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[ChartOfAccounts.salesDiscountCode]!,
            debitMinor: draft.discountMinor,
          ),
        if (subtotalMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[ChartOfAccounts.salesRevenueCode]!,
            creditMinor: subtotalMinor,
          ),
        if (totalCogsMinor > 0) ...[
          _JournalLineDraft(
            accountId: accountsByCode[ChartOfAccounts.cogsCode]!,
            debitMinor: totalCogsMinor,
          ),
          _JournalLineDraft(
            accountId: accountsByCode[ChartOfAccounts.inventoryCode]!,
            creditMinor: totalCogsMinor,
          ),
        ],
      ];

      final totalDebit = lines.fold<int>(0, (sum, l) => sum + l.debitMinor);
      final totalCredit = lines.fold<int>(0, (sum, l) => sum + l.creditMinor);
      if (totalDebit != totalCredit) {
        throw StateError('Unbalanced journal entry: debit=\$totalDebit, credit=\$totalCredit');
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
    if (!const {'cash', 'credit', 'bank'}.contains(draft.paymentMethod)) {
      throw ArgumentError('Unsupported payment method: \${draft.paymentMethod}');
    }
    if (draft.partialPaymentMethod != null &&
        !const {'cash', 'bank'}.contains(draft.partialPaymentMethod)) {
      throw ArgumentError(
        'Unsupported partial payment method: \${draft.partialPaymentMethod}',
      );
    }
    if (!const {'customer', 'supplier', 'employee'}.contains(draft.partyType)) {
      throw ArgumentError('Unsupported party type: \${draft.partyType}');
    }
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
