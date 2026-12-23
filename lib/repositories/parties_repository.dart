import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

enum PartyType { customer, supplier, employee }

class PartiesRepository {
  String _tableFor(PartyType type) {
    switch (type) {
      case PartyType.supplier:
        return 'suppliers';
      case PartyType.employee:
        return 'employees';
      case PartyType.customer:
      default:
        return 'customers';
    }
  }

  String _partyTypeString(PartyType type) {
    switch (type) {
      case PartyType.supplier:
        return 'supplier';
      case PartyType.employee:
        return 'employee';
      case PartyType.customer:
      default:
        return 'customer';
    }
  }

  // جلب كل الأطراف النشطة - تستخدمها الفواتير في الـ Dropdown
  Future<List<Map<String, dynamic>>> getAll(
    PartyType type, {
    bool includeInactive = false,
  }) async {
    final db = await AppDatabase.instance.database;
    final where = includeInactive ? null : 'active = 1';
    return db.query(
      _tableFor(type),
      columns: ['id', 'name', 'phone', 'active'],
      where: where,
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<Map<String, dynamic>?> getById(PartyType type, int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      _tableFor(type),
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }

  // إضافة طرف جديد + رصيد افتتاحي بقيد محاسبي
  // openingBalanceMinor بالهللة: 100.50 = 10050
  // عميل / موظف: عليه لك = مدين 1120 / 1130
  // مورد: له عليك = دائن 2010
  Future<int> add(
    PartyType type, {
    required String name,
    String? phone,
    int openingBalanceMinor = 0,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('اسم الطرف مطلوب');
    }
    if (openingBalanceMinor < 0) {
      throw ArgumentError('الرصيد الافتتاحي لا يمكن أن يكون سالباً');
    }

    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      // 1. انشئ الطرف
      final partyId = await txn.insert(_tableFor(type), {
        'name': cleanName,
        'phone': phone?.trim(),
        'active': 1,
      });

      // 2. إذا ما فيه رصيد افتتاحي، انتهينا هنا
      if (openingBalanceMinor == 0) return partyId;

      // 3. تأكد من وجود شجرة الحسابات الأساسية
      final accountsByCode = await ChartOfAccounts.ensureDefaults(txn);

      final partyTypeStr = _partyTypeString(type);

      // حساب الطرف حسب النوع
      final partyAccountCode = switch (type) {
        PartyType.supplier => ChartOfAccounts.accountsPayableCode, // 2010
        PartyType.employee => ChartOfAccounts.employeeReceivableCode, // 1130
        PartyType.customer => ChartOfAccounts.accountsReceivableCode, // 1120
      };

      final partyAccountId = accountsByCode[partyAccountCode];
      final equityAccountId = accountsByCode[ChartOfAccounts.equityCode]; // 3010

      if (partyAccountId == null || equityAccountId == null) {
        throw StateError('شجرة الحسابات غير مكتملة: لم يتم العثور على حساب الطرف أو رأس المال');
      }

      // 4. انشئ القيد الافتتاحي
      final entryId = await txn.insert('journal_entries', {
        'reference': 'OPEN-${partyTypeStr.toUpperCase()}-$partyId',
        'description': 'رصيد افتتاحي - $partyTypeStr: $cleanName',
      });

      // 5. سطرين القيد - متوازنين
      if (type == PartyType.supplier) {
        // مورد: له عليك
        // من حـ / رأس المال 3010 مدين
        // إلى حـ / الموردين 2010 دائن
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': equityAccountId,
          'debit_minor': openingBalanceMinor,
          'credit_minor': 0,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': partyAccountId,
          'debit_minor': 0,
          'credit_minor': openingBalanceMinor,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
      } else {
        // عميل / موظف: عليه لك
        // من حـ / العملاء 1120 مدين
        // إلى حـ / رأس المال 3010 دائن
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': partyAccountId,
          'debit_minor': openingBalanceMinor,
          'credit_minor': 0,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
        await txn.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': equityAccountId,
          'debit_minor': 0,
          'credit_minor': openingBalanceMinor,
          'party_type': partyTypeStr,
          'party_id': partyId,
        });
      }

      return partyId;
    });
  }

  // تعديل الاسم والهاتف فقط - الرصيد الافتتاحي لا يتعدل من هنا
  // إذا تبي تعدل الرصيد، سوي سند أو قيد يومية
  Future<int> update(
    PartyType type,
    int id, {
    required String name,
    String? phone,
  }) async {
    final db = await AppDatabase.instance.database;
    return db.update(
      _tableFor(type),
      {
        'name': name.trim(),
        'phone': phone?.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // إيقاف طرف - ما نحذف عشان ما نكسر القيود القديمة
  Future<int> deactivate(PartyType type, int id) async {
    final db = await AppDatabase.instance.database;
    return db.update(
      _tableFor(type),
      {'active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> activate(PartyType type, int id) async {
    final db = await AppDatabase.instance.database;
    return db.update(
      _tableFor(type),
      {'active': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // رصيد الطرف من القيود - هذا اللي بيستخدمه كشف الحساب والتقارير
  // عميل: مدين - دائن = عليه لك
  // مورد: دائن - مدين = له عليك
  Future<int> getBalanceMinor(PartyType type, int partyId) async {
    final db = await AppDatabase.instance.database;
    final partyTypeStr = _partyTypeString(type);
    final rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(debit_minor), 0) AS total_debit,
        COALESCE(SUM(credit_minor), 0) AS total_credit
      FROM journal_lines
      WHERE party_type = ? AND party_id = ?
      ''',
      [partyTypeStr, partyId],
    );
    final debit = (rows.first['total_debit'] as int?) ?? 0;
    final credit = (rows.first['total_credit'] as int?) ?? 0;

    if (type == PartyType.supplier) {
      return credit - debit; // له عليك
    }
    return debit - credit; // عليه لك
  }

  // كشف حساب الطرف - افتتاحي + فواتير + سندات
  // لازم تكون عدلت sales_repository و purchases_repository
  // وأضفت party_type و party_id في سطر حساب الذمم
  Future<List<Map<String, dynamic>>> getStatement(
    PartyType type,
    int partyId,
  ) async {
    final db = await AppDatabase.instance.database;
    final partyTypeStr = _partyTypeString(type);
    return db.rawQuery(
      '''
      SELECT
        je.id AS entry_id,
        je.reference AS reference,
        je.description AS description,
        je.posted_at AS posted_at,
        jl.debit_minor AS debit_minor,
        jl.credit_minor AS credit_minor
      FROM journal_lines jl
      JOIN journal_entries je ON je.id = jl.entry_id
      WHERE jl.party_type = ? AND jl.party_id = ?
      ORDER BY je.id ASC
      ''',
      [partyTypeStr, partyId],
    );
  }
}
