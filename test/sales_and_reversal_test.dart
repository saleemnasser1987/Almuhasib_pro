import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/repositories/sales_repository.dart';
import 'package:almuhasib_pro/services/invoice_reversal_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SalesRepository & InvoiceReversalService', () {
    late AppDatabase appDb;
    late Database db;
    late SalesRepository salesRepo;
    late InvoiceReversalService reversalService;
    late int productId;
    late int customerId;
    late int groupId;
    late int bankAccountId;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      salesRepo = SalesRepository(appDatabase: appDb);
      reversalService = InvoiceReversalService(appDatabase: appDb);

      groupId = await db.insert('product_groups', {
        'code': '001',
        'name': 'عام',
        'next_item_seq': 0,
        'active': 1,
      });

      bankAccountId = await db.insert('accounts', {
        'code': 'BANK-TEST',
        'name': 'بنك الاختبار',
        'account_type': 'asset',
      });

      productId = await db.insert('products', {
        'group_id': groupId,
        'sku': '001-0001',
        'name': 'صنف اختبار',
        'sell_price_minor': 3500,
        'stock_milli': 10000,
        'active': 1,
        'last_cost_minor': 2000,
        'avg_cost_minor': 2000,
      });

      customerId = await db.insert('customers', {
        'name': 'عميل اختبار',
        'active': 1,
      });
    });

    tearDown(() async {
      await appDb.close();
    });

    Future<void> expectJournalBalanced(String reference) async {
      final entryRows = await db.query(
        'journal_entries',
        columns: ['id'],
        where: 'reference = ?',
        whereArgs: [reference],
      );
      final entryCount = entryRows.length;

      final linesCount = entryCount == 0
          ? 0
          : (Sqflite.firstIntValue(
                await db.rawQuery(
                  'SELECT COUNT(*) FROM journal_lines WHERE entry_id = ?',
                  [entryRows.first['id']],
                ),
              ) ??
              0);

      final rows = await db.rawQuery('''
        SELECT
          COALESCE(SUM(jl.debit_minor), 0) AS total_debit,
          COALESCE(SUM(jl.credit_minor), 0) AS total_credit
        FROM journal_lines jl
        INNER JOIN journal_entries je ON je.id = jl.entry_id
        WHERE je.reference = ?
      ''', [reference]);

      final debit = (rows.first['total_debit'] as int?) ?? 0;
      final credit = (rows.first['total_credit'] as int?) ?? 0;

      expect(
        debit,
        greaterThan(0),
        reason:
            'Journal for $reference has no debit lines (entries=$entryCount, lines=$linesCount, debit=$debit, credit=$credit)',
      );
      expect(
        debit,
        equals(credit),
        reason:
            'Journal for $reference is unbalanced (entries=$entryCount, lines=$linesCount, debit=$debit, credit=$credit)',
      );
    }

    test('posts cash sale, updates stock/cash, and balances journal', () async {
      final draft = SaleInvoiceInput(
        invoiceNumber: 'S-1001',
        partyId: customerId,
        partyType: 'customer',
        paymentMethod: 'cash',
        discountMinor: 0,
        paidMinor: 7000,
        accountId: bankAccountId,
        items: [
          SaleItemInput(
            productId: productId,
            description: 'وحدتان',
            qtyMilli: 2000,
            unitPriceMinor: 3500,
          ),
        ],
      );

      final saleId = await salesRepo.postSale(draft);
      final inv = (await db.query(
        'sales',
        columns: ['total_minor', 'paid_minor', 'account_id'],
        where: 'id = ?',
        whereArgs: [saleId],
      )).first;
      expect(inv['total_minor'], equals(7000));
      expect(inv['paid_minor'], equals(7000));
      expect(inv['account_id'], equals(bankAccountId));

      final prod = (await db.query(
        'products',
        columns: ['stock_milli'],
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(prod['stock_milli'], equals(8000));

      final cashRows = await db.query('cash_transactions');
      expect(cashRows.length, equals(1));
      expect(cashRows.first['direction'], equals('in'));
      expect(cashRows.first['amount_minor'], equals(7000));
      expect(cashRows.first['account_id'], equals(bankAccountId));

      await expectJournalBalanced('SALE-$saleId');
    });

    test('posts credit sale with discount and balances journal', () async {
      final draft = SaleInvoiceInput(
        invoiceNumber: 'S-1002',
        partyId: customerId,
        partyType: 'customer',
        paymentMethod: 'credit',
        discountMinor: 500,
        paidMinor: 2000,
        accountId: bankAccountId,
        items: [
          SaleItemInput(
            productId: productId,
            description: 'وحدة واحدة',
            qtyMilli: 1000,
            unitPriceMinor: 3500,
          ),
        ],
      );

      final saleId = await salesRepo.postSale(draft);
      final inv = (await db.query(
        'sales',
        columns: ['subtotal_minor', 'total_minor'],
        where: 'id = ?',
        whereArgs: [saleId],
      )).first;
      expect(inv['subtotal_minor'], equals(3500));
      expect(inv['total_minor'], equals(3000));

      await expectJournalBalanced('SALE-$saleId');
    });

    test('rejects sale when stock is insufficient without side effects', () async {
      final draft = SaleInvoiceInput(
        invoiceNumber: 'S-1003',
        partyId: customerId,
        partyType: 'customer',
        paymentMethod: 'credit',
        discountMinor: 0,
        paidMinor: 0,
        items: [
          SaleItemInput(
            productId: productId,
            description: 'كمية أكبر من الرصيد',
            qtyMilli: 50000,
            unitPriceMinor: 3500,
          ),
        ],
      );

      await expectLater(
        () => salesRepo.postSale(draft),
        throwsA(isA<InsufficientStockException>()),
      );

      final salesCount = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM sales'),
      );
      expect(salesCount, equals(0));
    });

    test('voidSale reverses stock, cash, and posts balanced reversal entry', () async {
      final saleId = await salesRepo.postSale(
        SaleInvoiceInput(
          invoiceNumber: 'S-1004',
          partyId: customerId,
          partyType: 'customer',
          paymentMethod: 'cash',
          discountMinor: 0,
          paidMinor: 7000,
          accountId: bankAccountId,
          items: [
            SaleItemInput(
              productId: productId,
              description: 'وحدتان',
              qtyMilli: 2000,
              unitPriceMinor: 3500,
            ),
          ],
        ),
      );

      await reversalService.voidSale(saleId);

      final sale = (await db.query(
        'sales',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [saleId],
      )).first;
      expect(sale['status'], equals('void'));

      final prod = (await db.query(
        'products',
        columns: ['stock_milli'],
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(prod['stock_milli'], equals(10000));

      final bal = Sqflite.firstIntValue(await db.rawQuery('''
        SELECT COALESCE(
          SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
          0
        )
        FROM cash_transactions
      '''));
      expect(bal, equals(0));

      await expectJournalBalanced('VOID-SALE-$saleId');
    });
  });
}
