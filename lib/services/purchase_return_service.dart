import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

class PurchaseReturnService {
  Future<List<Map<String, Object?>>> items(String invoiceNumber) async {
    final db = await AppDatabase.instance.database;
    return db.rawQuery(
        'SELECT i.id, i.description, i.qty_milli, '
        'COALESCE((SELECT SUM(qty_milli) FROM purchase_returns WHERE purchase_item_id=i.id),0) returned '
        'FROM purchase_items i JOIN purchases x ON x.id=i.purchase_id '
        "WHERE x.invoice_number=? AND x.status='posted'",
        [invoiceNumber.trim()]);
  }

  /// يُسقط المرتجع من دين المورد أولاً، والباقي يُسترد نقداً.
  Future<(int, int)> returnItem(int itemId, int qty) async {
    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      final item = (await txn.query('purchase_items', where: 'id=?', whereArgs: [itemId])).single;
      final bill =
          (await txn.query('purchases', where: 'id=?', whereArgs: [item['purchase_id']])).single;
      Future<int> sum(String column, String key, Object id) async =>
          ((await txn.rawQuery(
                  'SELECT COALESCE(SUM($column),0) v FROM purchase_returns WHERE $key=?', [id]))
              .first['v'] as num)
              .toInt();
      final bought = item['qty_milli'] as int;
      final before = await sum('qty_milli', 'purchase_item_id', itemId);
      if (bill['status'] != 'posted' || qty <= 0 || before + qty > bought) {
        throw StateError('الكمية المرتجعة غير صحيحة');
      }
      final product =
          (await txn.query('products', where: 'id=?', whereArgs: [item['product_id']])).single;
      final stock = product['stock_milli'] as int;
      if (qty > stock) throw StateError('الكمية أكبر من المتوفر في المخزون');

      final subtotal = bill['subtotal_minor'] as int;
      final line = item['line_total_minor'] as int;
      final net = subtotal == 0 ? 0.0 : line * (bill['total_minor'] as int) / subtotal;
      int share(num value, int q) => (value * q / bought).round();
      final amount = share(net, before + qty) - share(net, before);
      final gross = share(line, before + qty) - share(line, before);
      final debt = (bill['total_minor'] as int) -
          (bill['paid_minor'] as int) -
          await sum('credit_minor', 'purchase_id', bill['id'] as int);
      final credit = amount < debt ? amount : debt;
      final refund = amount - credit;

      final returnId = await txn.insert('purchase_returns', {
        'purchase_id': bill['id'],
        'purchase_item_id': itemId,
        'qty_milli': qty,
        'amount_minor': amount,
        'credit_minor': credit,
      });
      // إعادة حساب متوسط التكلفة للكمية المتبقية
      final left = stock - qty;
      final value = stock * (product['avg_cost_minor'] as int) -
          qty * (item['unit_cost_minor'] as int);
      await txn.update(
          'products',
          {
            'stock_milli': left,
            if (left > 0 && value >= 0) 'avg_cost_minor': (value / left).round(),
          },
          where: 'id=?',
          whereArgs: [item['product_id']]);
      await txn.insert('inventory_movements', {
        'product_id': item['product_id'],
        'purchase_item_id': itemId,
        'source': 'return',
        'qty_delta_milli': -qty,
      });

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final entryId = await txn.insert('journal_entries', {
        'reference': 'RET-PUR-$returnId',
        'description': 'مرتجع مشتريات من فاتورة ${bill['invoice_number']}',
      });
      Future<void> post(Object account, int debit, int creditAmount, {bool party = false}) async {
        if (debit == 0 && creditAmount == 0) return;
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': account,
          'party_type': party ? bill['party_type'] : null,
          'party_id': party ? bill['party_id'] : null,
          'debit_minor': debit,
          'credit_minor': creditAmount,
        });
      }

      final method = bill['payment_method'] == 'bank' ? 'bank' : 'cash';
      final cashAccount = bill['account_id'] ??
          accounts[method == 'bank' ? ChartOfAccounts.bankCode : ChartOfAccounts.cashCode]!;
      await post(accounts[ChartOfAccounts.accountsPayableCode]!, credit, 0, party: true);
      await post(cashAccount, refund, 0);
      await post(accounts[ChartOfAccounts.purchaseDiscountCode]!, gross - amount, 0);
      await post(accounts[ChartOfAccounts.inventoryCode]!, 0, gross);
      if (refund > 0) {
        await txn.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': method,
          'amount_minor': refund,
          'purchase_id': bill['id'],
          'account_id': bill['account_id'],
          'description': 'مرتجع مشتريات من فاتورة ${bill['invoice_number']}',
        });
      }
      return (amount, refund);
    });
  }
}
