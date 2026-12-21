import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/purchase_invoice.dart';

class PurchasesRepository {
  final AppDatabase _db;

  PurchasesRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  Future<PostedPurchaseResult> postPurchase(PurchaseInvoiceDraft draft) async {
    _validateDraft(draft);

    return _db.transaction<PostedPurchaseResult>((txn) async {
      final partyType = draft.partyType;
      final partyId = draft.partyId ?? draft.supplierId;
      final paymentMethod = draft.paymentMethod;

      if (partyId != null) {
        final table = switch (partyType) {
          'customer' => 'customers',
          'employee' => 'employees',
          _ => 'suppliers',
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
      final preparedItems = <_PreparedPurchaseItem>[];

      for (final item in draft.items) {
        if (item.qtyMilli <= 0 || item.unitCostMinor < 0) {
          throw ArgumentError(
            'Invalid item quantity or cost for product \${item.productId}',
          );
        }

        final prodRows = await txn.query(
          'products',
          columns: ['id', 'name', 'active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (prodRows.isEmpty) {
          throw StateError('Product not found: \${item.productId}');
        }
        if ((prodRows.first['active'] as int?) != 1) {
          throw StateError('Product is inactive: \${item.productId}');
        }

        final lineTotalMinor = item.lineTotalMinor;
        subtotalMinor += lineTotalMinor;

        preparedItems.add(
          _PreparedPurchaseItem(
            productId: item.productId,
            description: item.description.trim().isEmpty
                ? (prodRows.first['name'] as String)
                : item.description.trim(),
            qtyMilli: item.qtyMilli,
            unitCostMinor: item.unitCostMinor,
            lineTotalMinor: lineTotalMinor,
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
        throw ArgumentError('Credit purchases require a party account.');
      }

      final payableMinor = totalMinor - draft.paidMinor;
      final supplierFk = partyType == 'supplier' ? partyId : draft.supplierId;

      final purchaseId = await txn.insert(
        'purchases',
        {
          'invoice_number': draft.invoiceNumber.trim(),
          'supplier_id': supplierFk,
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
        final purchaseItemId = await txn.insert('purchase_items', {
          'purchase_id': purchaseId,
          'product_id': p.productId,
          'description': p.description,
          'qty_milli': p.qtyMilli,
          'unit_cost_minor': p.unitCostMinor,
          'line_total_minor': p.lineTotalMinor,
        });

        await txn.rawUpdate(
          'UPDATE products SET stock_milli = stock_milli + ?, buy_price_minor = ? WHERE id = ?',
          [p.qtyMilli, p.unitCostMinor, p.productId],
        );

        await txn.insert('inventory_movements', {
          'product_id': p.productId,
          'purchase_item_id': purchaseItemId,
          'source': 'purchase',
          'qty_delta_milli': p.qtyMilli,
        });
      }

      final effectiveMethod = paymentMethod == 'credit'
          ? (draft.partialPaymentMethod == 'bank' ? 'bank' : 'cash')
          : (paymentMethod == 'bank' ? 'bank' : 'cash');

      if (draft.paidMinor > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': effectiveMethod,
          'amount_minor': draft.paidMinor,
          'purchase_id': purchaseId,
          'description': 'مدفوعات فاتورة مشتريات \${draft.invoiceNumber.trim()} (\$effectiveMethod)',
        });
      }

      final accountsByCode = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert(
        'journal_entries',
        {
          'reference': 'PUR-\${draft.invoiceNumber.trim()}',
          'description': 'قيد اعتماد فاتورة مشتريات \${draft.invoiceNumber.trim()}',
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      final disbursementAccountCode = effectiveMethod == 'bank'
          ? ChartOfAccounts.bankCode
          : ChartOfAccounts.cashCode;
      final payableAccountCode = switch (partyType) {
        'employee' => ChartOfAccounts.employeePayableCode,
        'customer' => ChartOfAccounts.accountsReceivableCode,
        _ => ChartOfAccounts.accountsPayableCode,
      };

      final lines = <_JournalLineDraft>[
        if (totalMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[ChartOfAccounts.inventoryCode]!,
            debitMinor: totalMinor,
          ),
        if (draft.paidMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[disbursementAccountCode]!,
            creditMinor: draft.paidMinor,
          ),
        if (payableMinor > 0)
          _JournalLineDraft(
            accountId: accountsByCode[payableAccountCode]!,
            creditMinor: payableMinor,
          ),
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

      return PostedPurchaseResult(
        purchaseId: purchaseId,
        journalEntryId: entryId,
        subtotalMinor: subtotalMinor,
        discountMinor: draft.discountMinor,
        totalMinor: totalMinor,
        paidMinor: draft.paidMinor,
      );
    });
  }

  void _validateDraft(PurchaseInvoiceDraft draft) {
    if (draft.invoiceNumber.trim().isEmpty) {
      throw ArgumentError('Invoice number is required.');
    }
    if (draft.items.isEmpty) {
      throw ArgumentError('Purchase invoice must have at least one item.');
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
    if (!const {'supplier', 'customer', 'employee'}.contains(draft.partyType)) {
      throw ArgumentError('Unsupported party type: \${draft.partyType}');
    }
  }
}

class _PreparedPurchaseItem {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitCostMinor;
  final int lineTotalMinor;

  const _PreparedPurchaseItem({
    required this.productId,
    required this.description,
    required this.qtyMilli,
    required this.unitCostMinor,
    required this.lineTotalMinor,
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
