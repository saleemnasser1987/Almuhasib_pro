import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/cash_expense.dart';

class CashboxRepository {
  final AppDatabase _db;

  CashboxRepository({AppDatabase? database})
      : _db = database ?? AppDatabase.instance;

  /// يحسب رصيد الصندوق الحالي بالوحدات الصغرى (موجب = وارد أعلى من الصادر).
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

  Future<List<CashTransactionRecord>> getRecentTransactions({int limit = 100}) async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_transactions',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(CashTransactionRecord.fromMap).toList();
  }

  /// يسجل مصروفاً تشغيلياً داخل معاملة واحدة مع قيد محاسبي متوازن.
  Future<int> recordExpense({
    required String category,
    required String title,
    required int amountMinor,
    String expenseAccountCode = '5100',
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

    return _db.transaction<int>((txn) async {
      final expenseId = await txn.insert('expenses', {
        'category': cleanCategory,
        'title': cleanTitle,
        'amount_minor': amountMinor,
      });

      await txn.insert('cash_transactions', {
        'direction': 'out',
        'amount_minor': amountMinor,
        'expense_id': expenseId,
        'description': '$cleanCategory: $cleanTitle',
      });

      final cashAccountId = await _ensureAccount(
        txn,
        code: '1010',
        name: 'الصندوق',
        type: 'asset',
      );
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
        'account_id': cashAccountId,
        'debit_minor': 0,
        'credit_minor': amountMinor,
      });

      return expenseId;
    });
  }

  /// يسجل حركة صندوق يدوية (إيداع رأس مال/إيراد آخر أو سحب) مع قيد متوازن.
  Future<int> recordManualCash({
    required CashDirection direction,
    required int amountMinor,
    required String description,
    String offsetAccountCode = '3010',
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

    return _db.transaction<int>((txn) async {
      final isIn = direction == CashDirection.inFlow;
      final cashTxId = await txn.insert('cash_transactions', {
        'direction': isIn ? 'in' : 'out',
        'amount_minor': amountMinor,
        'description': cleanDesc,
      });

      final cashAccountId = await _ensureAccount(
        txn,
        code: '1010',
        name: 'الصندوق',
        type: 'asset',
      );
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
        'account_id': isIn ? cashAccountId : offsetAccountId,
        'debit_minor': amountMinor,
        'credit_minor': 0,
      });
      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': isIn ? offsetAccountId : cashAccountId,
        'debit_minor': 0,
        'credit_minor': amountMinor,
      });

      return cashTxId;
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
