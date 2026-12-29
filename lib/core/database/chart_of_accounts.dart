import 'package:sqflite/sqflite.dart';

class ChartOfAccounts {
  static const String cashCode = '1010';
  static const String mainCashCode = '1015';
  static const String bankCode = '1020';
  static const String accountsReceivableCode = '1120';
  static const String employeeReceivableCode = '1130';
  static const String inventoryCode = '1200';
  static const String accountsPayableCode = '2010';
  static const String employeePayableCode = '2020';
  static const String taxPayableCode = '2140';
  static const String equityCode = '3010';
  static const String salesRevenueCode = '4010';
  static const String otherIncomeCode = '4020';
  static const String purchaseDiscountCode = '4110';
  static const String salesReturnCode = '4120';
  static const String cogsCode = '5010';
  static const String salesDiscountCode = '5020';
  static const String operatingExpenseCode = '5100';
  static const String inventoryAdjustmentCode = '5110';

  static const List<(String code, String name, String type)> defaultAccounts = [
    (cashCode, 'صندوق اليومية', 'asset'),
    (mainCashCode, 'الصندوق الرئيسي', 'asset'),
    (bankCode, 'البنك / التحويل', 'asset'),
    (accountsReceivableCode, 'العملاء', 'asset'),
    (employeeReceivableCode, 'ذمم الموظفين', 'asset'),
    (inventoryCode, 'المخزون', 'asset'),
    (accountsPayableCode, 'الموردون', 'liability'),
    (employeePayableCode, 'مستحقات الموظفين', 'liability'),
    (taxPayableCode, 'ضريبة مستحقة', 'liability'),
    (equityCode, 'رأس المال / جاري المالك', 'equity'),
    (salesRevenueCode, 'إيرادات المبيعات', 'income'),
    (otherIncomeCode, 'إيرادات أخرى', 'income'),
    (purchaseDiscountCode, 'خصم مكتسب / خصم مشتريات', 'income'),
    (salesReturnCode, 'مرتجع مبيعات', 'income'),
    (cogsCode, 'تكلفة البضاعة المباعة', 'expense'),
    (salesDiscountCode, 'خصم مسموح به', 'expense'),
    (operatingExpenseCode, 'مصروفات تشغيلية', 'expense'),
    (inventoryAdjustmentCode, 'تسوية مخزون / تالف', 'expense'),
  ];

  static Future<Map<String, int>> ensureDefaults(Transaction txn) async {
    final batch = txn.batch();
    for (final (code, name, type) in defaultAccounts) {
      batch.insert(
        'accounts',
        {'code': code, 'name': name, 'account_type': type},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
    await txn.rawUpdate("UPDATE accounts SET name='صندوق اليومية' WHERE code=?", [cashCode]);

    final codes = defaultAccounts.map((a) => a.$1).toList(growable: false);
    final placeholders = List.filled(codes.length, '?').join(',');
    final rows = await txn.rawQuery(
      'SELECT id, code FROM accounts WHERE code IN ($placeholders)',
      codes,
    );

    final ids = <String, int>{};
    for (final row in rows) {
      ids[row['code'] as String] = row['id'] as int;
    }
    return ids;
  }
}
