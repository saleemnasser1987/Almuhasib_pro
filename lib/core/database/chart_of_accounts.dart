import 'package:sqflite/sqflite.dart';

class ChartOfAccounts {
  // ===== الأصول =====
  static const String cashCode = '1010'; // الصندوق
  static const String bankCode = '1020'; // البنك / التحويل
  static const String accountsReceivableCode = '1120'; // العملاء
  static const String employeeReceivableCode = '1130'; // ذمم الموظفين

  // ===== الخصوم =====
  static const String accountsPayableCode = '2010'; // الموردون
  static const String employeePayableCode = '2020'; // مستحقات الموظفين

  // ===== حقوق الملكية =====
  static const String equityCode = '3010'; // رأس المال / جاري المالك

  // ===== الإيرادات =====
  static const String salesRevenueCode = '4010'; // إيراد المبيعات
  static const String salesDiscountCode = '4020'; // خصم المبيعات - يظهر مدين

  // ===== المصروفات / التكلفة =====
  static const String cogsCode = '5010'; // تكلفة البضاعة المباعة
  static const String inventoryCode = '1110'; // المخزون - أصل، بس محطوط هنا عشان الترتيب

  // كل الحسابات الأساسية - الترتيب مهم في التقارير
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

  // ===== الدالة الأساسية =====
  // DatabaseExecutor تقبل Database و Transaction الاثنين
  // عشان كذا تشتغل في _onCreate وفي _db.transaction بدون مشكلة
  static Future<Map<String, int>> ensureDefaults(DatabaseExecutor db) async {
    final Map<String, int> accountsByCode = {};

    for (final acc in defaults) {
      final code = acc['code']!;
      // هل الحساب موجود؟
      final rows = await db.query(
        'accounts',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: [code],
        limit: 1,
      );

      if (rows.isNotEmpty) {
        accountsByCode[code] = rows.first['id'] as int;
      } else {
        // مو موجود - ازرعه
        final id = await db.insert('accounts', {
          'code': code,
          'name': acc['name']!,
          'account_type': acc['type']!,
        });
        accountsByCode[code] = id;
      }
    }

    return accountsByCode;
  }

  // دالة مساعدة - تجيب id حساب واحد بالكود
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

  // دالة مساعدة - تجيب كل الحسابات للتقارير
  static Future<List<Map<String, dynamic>>> getAll(DatabaseExecutor db) async {
    return db.query('accounts', orderBy: 'code ASC');
  }
}
