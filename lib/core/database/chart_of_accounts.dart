import 'package:sqflite/sqflite.dart';

class ChartOfAccounts {
  static const String cashCode = '1010';
  static const String bankCode = '1020';
  static const String accountsReceivableCode = '1120';
  static const String employeeReceivableCode = '1130';
  static const String inventoryCode = '1200';
  static const String accountsPayableCode = '2010';
  static const String employeePayableCode = '2020';
  static const String equityCode = '3010';
  static const String salesRevenueCode = '4010';
  static const String cogsCode = '5010';
  static const String salesDiscountCode = '5020';
  static const String operatingExpenseCode = '5100';

  static const List<(String code, String name, String type)> defaultAccounts = [
    (cashCode, 'الصندوق', 'asset'),
    (bankCode, 'البنك / التحويل', 'asset'),
    (accountsReceivableCode, 'العملاء', 'asset'),
    (employeeReceivableCode, 'ذمم الموظفين', 'asset'),
    (inventoryCode, 'المخزون', 'asset'),
    (accountsPayableCode, 'الموردون', 'liability'),
    (employeePayableCode, 'مستحقات الموظفين', 'liability'),
    (equityCode, 'رأس المال / جاري المالك', 'equity'),
    (salesRevenueCode, 'إيرادات المبيعات', 'income'),
    (cogsCode, 'تكلفة البضاعة المباعة', 'expense'),
    (salesDiscountCode, 'خصم مسموح به', 'expense'),
    (operatingExpenseCode, 'مصروفات تشغيلية', 'expense'),
  ];

  static Future<Map<String, int>> ensureDefaults(Transaction txn) async {
    final ids = <String, int>{};
    for (final (code, name, type) in defaultAccounts) {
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
      ids[code] = rows.first['id'] as int;
    }
    return ids;
  }
}
