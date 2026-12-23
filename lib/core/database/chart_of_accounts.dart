import 'package:sqflite/sqflite.dart';

class ChartOfAccounts {
  static const String cashCode = '1010';
  static const String bankCode = '1020';
  static const String inventoryCode = '1110';
  static const String accountsReceivableCode = '1120';
  static const String employeeReceivableCode = '1130';
  static const String accountsPayableCode = '2010';
  static const String employeePayableCode = '2020';
  static const String equityCode = '3010';
  static const String salesRevenueCode = '4010';
  static const String salesDiscountCode = '4020';
  static const String cogsCode = '5010';

  static const List<Map<String, String>> defaults = [
    {'code': '1010', 'name': 'الصندوق', 'type': 'asset'},
    {'code': '1020', 'name': 'البنك / التحويل', 'type': 'asset'},
    {'code': '1110', 'name': 'المخزون', 'type': 'asset'},
    {'code': '1120', 'name': 'العملاء', 'type': 'asset'},
    {'code': '1130', 'name': 'ذمم الموظفين', 'type': 'asset'},
    {'code': '2010', 'name': 'الموردون', 'type': 'liability'},
    {'code': '2020', 'name': 'مستحقات الموظفين', 'type': 'liability'},
    {'code': '3010', 'name': 'رأس المال / جاري المالك', 'type': 'equity'},
    {'code': '4010', 'name': 'إيراد المبيعات', 'type': 'income'},
    {'code': '4020', 'name': 'خصم المبيعات', 'type': 'expense'},
    {'code': '5010', 'name': 'تكلفة البضاعة المباعة', 'type': 'expense'},
  ];

  static Future<Map<String, int>> ensureDefaults(DatabaseExecutor db) async {
    final Map<String, int> accountsByCode = {};
    for (final acc in defaults) {
      final code = acc['code']!;
      await db.insert(
        'accounts',
        {'code': code, 'name': acc['name']!, 'account_type': acc['type']!},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final rows = await db.query(
        'accounts',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: [code],
        limit: 1,
      );
      accountsByCode[code] = rows.first['id'] as int;
    }
    return accountsByCode;
  }

  static Future<int?> getAccountId(DatabaseExecutor db, String code) async {
    final rows = await db.query(
      'accounts',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: [code],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['id'] as int;
  }
}
