import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../models/cash_expense.dart';

class CashboxRepository {
  final AppDatabase _db;

  CashboxRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  Future<int> getBalanceMinor() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(
        SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
        0
      ) AS balance_minor
      FROM cash_transactions
    ''');
    return (rows.first['balance_minor'] as int?) ?? 0;
  }

  Future<int> getBalanceByMethod(String paymentMethod) async {
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(
        SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
        0
      ) AS balance_minor
      FROM cash_transactions
      WHERE payment_method = ?
    ''', [method]);
    return (rows.first['balance_minor'] as int?) ?? 0;
  }

  Future<List<CashTransactionRecord>> getRecentTransactions({
    int limit = 100,
    String? paymentMethod,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_transactions',
      where: paymentMethod == null ? null : 'payment_method = ?',
      whereArgs: paymentMethod == null ? null : [paymentMethod],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(CashTransactionRecord.fromMap).toList();
  }

  Future<int> recordExpense({
    int? accountId,
    required String category,
    required String title,
    required int amountMinor,
    String paymentMethod = 'cash',
    String expenseAccountCode = ChartOfAccounts.operatingExpenseCode,
    String expenseAccountName = 'مصروفات تشغيلية',
  }) async {
    final cleanCategory = category.trim();
    final cleanTitle = title.trim();
    if (cleanCategory.isEmpty || cleanTitle.isEmpty) {
      throw ArgumentError('Expense category and title are required.');
    }
    if (amountMinor <= 0) {
      throw ArgumentError('Expense amount must be greater than zero.');
    }
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';

    return _db.transaction<int>((txn) async {
      final expenseId = await txn.insert('expenses', {
        'account_code': expenseAccountCode,
        'category': cleanCategory,
        'title': cleanTitle,
        'amount_minor': amountMinor,
      });

      await txn.insert('cash_transactions', {
        if (accountId != null) 'account_id': accountId,
        'direction': 'out',
        'payment_method': method,
        'amount_minor': amountMinor,
        'expense_id': expenseId,
        'description': '$cleanCategory: $cleanTitle',
      });

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final assetCode = method == 'bank'
          ? ChartOfAccounts.bankCode
          : ChartOfAccounts.cashCode;
      final expenseAccountId = await _ensureAccount(
        txn,
        code: expenseAccountCode,
        name: expenseAccountName,
        type: 'expense',
      );

      final entryId = await txn.insert(
        'journal_entries',
        {
          'reference': 'EXP-$expenseId',
          'description': 'قيد مصروف #$expenseId - $cleanTitle',
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': expenseAccountId,
        'debit_minor': amountMinor,
        'credit_minor': 0,
      });
      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': (accountId ?? accounts[assetCode]!),
        'debit_minor': 0,
        'credit_minor': amountMinor,
      });

      return expenseId;
    });
  }

  Future<int> recordManualCash({
    int? accountId,
    required CashDirection direction,
    required int amountMinor,
    required String description,
    String paymentMethod = 'cash',
    String offsetAccountCode = ChartOfAccounts.equityCode,
    String offsetAccountName = 'رأس المال / جاري المالك',
    String offsetAccountType = 'equity',
  }) async {
    final cleanDesc = description.trim();
    if (cleanDesc.isEmpty) {
      throw ArgumentError('Description is required.');
    }
    if (amountMinor <= 0) {
      throw ArgumentError('Amount must be greater than zero.');
    }
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';

    return _db.transaction<int>((txn) async {
      final isIn = direction == CashDirection.inFlow;
      final cashTxId = await txn.insert('cash_transactions', {
        if (accountId != null) 'account_id': accountId,
        'direction': isIn ? 'in' : 'out',
        'payment_method': method,
        'amount_minor': amountMinor,
        'description': cleanDesc,
      });

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final assetCode = method == 'bank'
          ? ChartOfAccounts.bankCode
          : ChartOfAccounts.cashCode;
      final assetAccountId = (accountId ?? accounts[assetCode]!);
      final offsetAccountId = await _ensureAccount(
        txn,
        code: offsetAccountCode,
        name: offsetAccountName,
        type: offsetAccountType,
      );

      final entryId = await txn.insert(
        'journal_entries',
        {
          'reference': 'CSH-$cashTxId',
          'description': 'حركة صندوق يدوية #$cashTxId - $cleanDesc',
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': isIn ? assetAccountId : offsetAccountId,
        'debit_minor': amountMinor,
        'credit_minor': 0,
      });
      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': isIn ? offsetAccountId : assetAccountId,
        'debit_minor': 0,
        'credit_minor': amountMinor,
      });

      return cashTxId;
    });
  }

  /// يعكس قيد السند وحركة الصندوق، ويبقى السند في السجل ملغى.
  Future<void> voidVoucher(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final v = (await txn.query('vouchers', where: 'id=?', whereArgs: [id])).single;
      if (v['voided'] == 1 || v['sale_id'] != null || v['purchase_id'] != null) {
        throw StateError('لا يمكن إلغاء هذا السند');
      }
      final original = (await txn.query('journal_entries',
              where: 'reference=?', whereArgs: ['VCH-$id']))
          .single;
      final label = 'إلغاء سند ${v['voucher_number']}';
      final entry = await txn.insert(
          'journal_entries', {'reference': 'VCH-VOID-$id', 'description': label});
      await txn.rawInsert(
          'INSERT INTO journal_lines(entry_id,account_id,party_type,party_id,debit_minor,credit_minor) '
          'SELECT ?,account_id,party_type,party_id,credit_minor,debit_minor '
          'FROM journal_lines WHERE entry_id=?',
          [entry, original['id']]);
      await txn.insert('cash_transactions', {
        'direction': v['voucher_type'] == 'receipt' ? 'out' : 'in',
        'payment_method': v['payment_method'],
        'amount_minor': v['amount_minor'],
        'account_id': v['account_id'],
        'description': label,
      });
      await txn.update('vouchers', {'voided': 1}, where: 'id=?', whereArgs: [id]);
    });
  }

  Future<int> recordReceipt({
    int? accountId,
    required String partyType,
    required int partyId,
    required int amountMinor,
    String paymentMethod = 'cash',
    int? saleId,
    String? description,
  }) =>
      _recordVoucher(
        accountId: accountId,
        voucherType: 'receipt',
        partyType: partyType,
        partyId: partyId,
        amountMinor: amountMinor,
        paymentMethod: paymentMethod,
        saleId: saleId,
        description: description,
      );

  Future<int> recordPayment({
    int? accountId,
    required String partyType,
    required int partyId,
    required int amountMinor,
    String paymentMethod = 'cash',
    int? purchaseId,
    String? description,
  }) =>
      _recordVoucher(
        accountId: accountId,
        voucherType: 'payment',
        partyType: partyType,
        partyId: partyId,
        amountMinor: amountMinor,
        paymentMethod: paymentMethod,
        purchaseId: purchaseId,
        description: description,
      );

  Future<int> _recordVoucher({
    int? accountId,
    required String voucherType,
    required String partyType,
    required int partyId,
    required int amountMinor,
    required String paymentMethod,
    int? saleId,
    int? purchaseId,
    String? description,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('مبلغ السند يجب أن يكون أكبر من صفر');
    }
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';
    final isReceipt = voucherType == 'receipt';

    return _db.transaction<int>((txn) async {
      if (saleId != null) {
        final rows = await txn.query(
          'sales',
          columns: ['total_minor', 'paid_minor', 'status'],
          where: 'id = ?',
          whereArgs: [saleId],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('الفاتورة غير موجودة: $saleId');
        final total = (rows.first['total_minor'] as int?) ?? 0;
        final paid = (rows.first['paid_minor'] as int?) ?? 0;
        if (paid + amountMinor > total) {
          throw StateError('مبلغ السند يتجاوز المتبقي على الفاتورة');
        }
        await txn.update(
          'sales',
          {'paid_minor': paid + amountMinor},
          where: 'id = ?',
          whereArgs: [saleId],
        );
      }

      if (purchaseId != null) {
        final rows = await txn.query(
          'purchases',
          columns: ['total_minor', 'paid_minor', 'status'],
          where: 'id = ?',
          whereArgs: [purchaseId],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('الفاتورة غير موجودة: $purchaseId');
        final total = (rows.first['total_minor'] as int?) ?? 0;
        final paid = (rows.first['paid_minor'] as int?) ?? 0;
        if (paid + amountMinor > total) {
          throw StateError('مبلغ السند يتجاوز المتبقي على الفاتورة');
        }
        await txn.update(
          'purchases',
          {'paid_minor': paid + amountMinor},
          where: 'id = ?',
          whereArgs: [purchaseId],
        );
      }

      final seqRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM vouchers',
      );
      final nextId = (seqRows.first['next_id'] as int?) ?? 1;
      final prefix = isReceipt ? 'RCV' : 'PAY';
      final voucherNumber = '$prefix-${nextId.toString().padLeft(6, '0')}';

      final voucherId = await txn.insert('vouchers', {
        'voucher_number': voucherNumber,
        'voucher_type': voucherType,
        'party_type': partyType,
        'party_id': partyId,
        'sale_id': saleId,
        'purchase_id': purchaseId,
        'payment_method': method,
        'amount_minor': amountMinor,
        'description': description?.trim(),
      });

      await txn.insert('cash_transactions', {
        if (accountId != null) 'account_id': accountId,
        'direction': isReceipt ? 'in' : 'out',
        'payment_method': method,
        'amount_minor': amountMinor,
        'sale_id': saleId,
        'purchase_id': purchaseId,
        'description': description?.trim() ?? 'سند $voucherNumber',
      });

      final accounts = await ChartOfAccounts.ensureDefaults(txn);
      final assetCode = method == 'bank'
          ? ChartOfAccounts.bankCode
          : ChartOfAccounts.cashCode;
      final partyAccountCode = isReceipt
          ? ChartOfAccounts.accountsReceivableCode
          : ChartOfAccounts.accountsPayableCode;

      final entryId = await txn.insert('journal_entries', {
        'reference': 'VCH-$voucherId',
        'description': 'قيد سند $voucherNumber',
      });

      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': isReceipt ? (accountId ?? accounts[assetCode]!) : accounts[partyAccountCode]!,
        'party_type': isReceipt ? null : partyType,
        'party_id': isReceipt ? null : partyId,
        'debit_minor': amountMinor,
        'credit_minor': 0,
      });
      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': isReceipt ? accounts[partyAccountCode]! : (accountId ?? accounts[assetCode]!),
        'party_type': isReceipt ? partyType : null,
        'party_id': isReceipt ? partyId : null,
        'debit_minor': 0,
        'credit_minor': amountMinor,
      });

      return voucherId;
    });
  }

  Future<int> _ensureAccount(
    Transaction txn, {
    required String code,
    required String name,
    required String type,
  }) async {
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
    return rows.first['id'] as int;
  }
}
