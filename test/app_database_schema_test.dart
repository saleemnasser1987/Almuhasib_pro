import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('AppDatabase Schema V1 Invariants', () {
    late AppDatabase appDb;
    late Database db;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
    });

    tearDown(() async {
      await appDb.close();
    });

    test('integrity_check returns ok', () async {
      final status = await appDb.integrityCheck();
      expect(status.toLowerCase(), 'ok');
    });

    test('rejects negative stock_milli', () async {
      expect(
        () => db.insert('products', {
          'name': 'صنف تجريبي',
          'stock_milli': -1000,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('rejects unbalanced journal_lines check constraint', () async {
      final acc1 = await db.insert('accounts', {
        'code': '1010',
        'name': 'الصندوق',
        'account_type': 'asset',
      });
      final entryId = await db.insert('journal_entries', {
        'reference': 'JE-BAD-1',
      });

      expect(
        () => db.insert('journal_lines', {
          'entry_id': entryId,
          'account_id': acc1,
          'debit_minor': 1000,
          'credit_minor': 500,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('enforces foreign keys on sales customer_id', () async {
      expect(
        () => db.insert('sales', {
          'invoice_number': 'INV-1',
          'customer_id': 99999,
          'status': 'draft',
          'subtotal_minor': 1000,
          'discount_minor': 0,
          'total_minor': 1000,
          'paid_minor': 0,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });
  });
}
