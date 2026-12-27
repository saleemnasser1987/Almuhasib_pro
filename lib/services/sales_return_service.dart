import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

class SalesReturnService {
  /// بنود الفاتورة مع الكمية المرتجعة سابقاً.
  Future<List<Map<String, Object?>>> items(String invoiceNumber) async {
    final db = await AppDatabase.instance.database;
    return db.rawQuery(
        'SELECT i.id, i.description, i.qty_milli, '
        'COALESCE((SELECT SUM(qty_milli) FROM sale_returns WHERE sale_item_id=i.id),0) returned '
        'FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        "WHERE s.invoice_number=? AND s.status='posted'",
        [invoiceNumber.trim()]);
  }

  /// يُسقط المرتجع من دين الفاتورة أولاً، والباقي يُرد نقداً. يعيد (القيمة، المردود نقداً).
  Future<(int, int)> returnItem(int itemId, int qty) async {
    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      final item = (await txn.query('sale_items', where: 'id=?', whereArgs: [itemId])).single;
      final sale = (await txn.query('sales', where: 'id=?', whereArgs: [item['sale_id']])).single;
      Future<int> sum(String column, String key, Object id) async =>
          ((await txn.rawQuery(
                  'SELECT COALESCE(SUM($column),0) v FROM sale_returns WHERE $key=?', [id]))
              .first['v'] as num)
              .toInt();
      final sold = item['qty_milli'] as int;
      final before = await sum('qty_milli', 'sale_item_id', itemId);
      if (sale['status'] != 'posted' || qty <= 0 || before + qty > sold) {
        throw StateError('الكمية المرتجعة غير صحيحة');
      }
      final subtotal = sale['subtotal_minor'] as int;
      final net = subtotal == 0
          ? 0.0
          : (item['line_total_minor'] as int) * (sale['total_minor'] as int) / subtotal;
      int upTo(int q) => (net * q / sold).round();
      final amount = upTo(before + qty) - upTo(before);
      final unitCost = item['cost_minor_snapshot'] as int;
      final cost = (before + qty) * unitCost ~/ 1000 - before * unitCost ~/ 1000;
      final debt = (sale['total_minor'] as int) -
          (sale['paid_minor'] as int) -
          await sum('credit_minor', 'sale_id', sale['id'] as int);
      final credit = amount < debt ? amount : debt;
      final refund = amount - credit;

      final returnId = await txn.insert('sale_returns', {
        'sale_id': sale['id'],
        'sale_item_id': itemId,
        'qty_milli': qty,
        'amount_minor': amount,
        'cost_minor': cost,
        'credit_minor': credit,
      });
      await txn.rawUpdate('UPDATE products SET stock_milli=stock_milli+? WHERE id=?',
          [qty, item['product_id']]);
      await txn.insert('inventory_movements', {
        'product_id': item['product_id'],
        'sale_item_id': itemId,
        'source': 'return',
        'qty_delta_milli': qty,
      });

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'RET-SALE-$returnId',
        'description': 'مرتجع من فاتورة ${sale['invoice_number']}',
      });
      Future<void> line(Object account, int debit, int creditAmount, {bool party = false}) async {
        if (debit == 0 && creditAmount == 0) return;
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': account,
          'party_type': party ? sale['party_type'] : null,
          'party_id': party ? sale['party_id'] : null,
          'debit_minor': debit,
          'credit_minor': creditAmount,
        });
      }

      final method = sale['payment_method'] == 'bank' ? 'bank' : 'cash';
      final cashAccount = sale['account_id'] ??
          accounts[method == 'bank' ? ChartOfAccounts.bankCode : ChartOfAccounts.cashCode]!;
      await line(accounts[ChartOfAccounts.salesReturnCode]!, amount, 0);
      await line(accounts[ChartOfAccounts.accountsReceivableCode]!, 0, credit, party: true);
      await line(cashAccount, 0, refund);
      await line(accounts[ChartOfAccounts.inventoryCode]!, cost, 0);
      await line(accounts[ChartOfAccounts.cogsCode]!, 0, cost);
      if (refund > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'payment_method': method,
          'amount_minor': refund,
          'sale_id': sale['id'],
          'account_id': sale['account_id'],
          'description': 'مرتجع من فاتورة ${sale['invoice_number']}',
        });
      }
      return (amount, refund);
    });
  }
}
