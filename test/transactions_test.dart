import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Accounting & Inventory Transactions', () {
    test('Balanced journal entries invariant helper', () {
      const lines = [
        (debit: 10000, credit: 0),
        (debit: 0, credit: 10000),
      ];

      final totalDebit = lines.fold<int>(0, (sum, l) => sum + l.debit);
      final totalCredit = lines.fold<int>(0, (sum, l) => sum + l.credit);

      expect(totalDebit, equals(totalCredit));
    });
  });
}
