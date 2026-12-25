import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/repositories/purchases_repository.dart';
import 'package:almuhasib_pro/services/invoice_reversal_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PurchasesRepository & InvoiceReversalService', () {
    late AppDatabase appDb;
    late Database db;
    late PurchasesRepository purchasesRepo;
    late InvoiceReversalService reversalService;
    late int productId;
    late int supplierId;
    late int groupId;
    late int bankAccountId;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      purchasesRepo = PurchasesRepository(appDatabase: appDb);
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
        'name': 'صنف مشتريات',
        'sell_price_minor': 2500,
        'stock_milli': 0,
        'active': 1,
        'last_cost_minor': 1000,
        'avg_cost_minor': 1000,
      });

      supplierId = await db.insert('suppliers', {
        'name': 'مورد اختبار',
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

    test('posts cash purchase, updates stock/cost/cash, and balances journal', () async {
      final draft = PurchaseInvoiceInput(
        invoiceNumber: 'P-1001',
        partyId: supplierId,
        partyType: 'supplier',
        paymentMethod: 'cash',
        discountMinor: 0,
        paidMinor: 6000,
        accountId: bankAccountId,
        items: [
          PurchaseItemInput(
            productId: productId,
            description: '3 وحدات',
            qtyMilli: 3000,
            unitCostMinor: 2000,
          ),
        ],
      );

      final purchaseId = await purchasesRepo.postPurchase(draft);
      expect(purchaseId, greaterThan(0));

      final inv = (await db.query(
        'purchases',
        columns: ['total_minor', 'paid_minor', 'account_id'],
        where: 'id = ?',
        whereArgs: [purchaseId],
      )).first;
      expect(inv['total_minor'], equals(6000));
      expect(inv['paid_minor'], equals(6000));
      expect(inv['account_id'], equals(bankAccountId));

      final prod = (await db.query(
        'products',
        columns: ['stock_milli', 'avg_cost_minor'],
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(prod['stock_milli'], equals(3000));
      expect(prod['avg_cost_minor'], equals(2000));

      final cashRows = await db.query('cash_transactions');
      expect(cashRows.length, equals(1));
      expect(cashRows.first['direction'], equals('out'));
      expect(cashRows.first['amount_minor'], equals(6000));
      expect(cashRows.first['account_id'], equals(bankAccountId));

      await expectJournalBalanced('PUR-$purchaseId');
    });

    test('posts credit purchase with discount and balances journal', () async {
      final draft = PurchaseInvoiceInput(
        invoiceNumber: 'P-1002',
        partyId: supplierId,
        partyType: 'supplier',
        paymentMethod: 'credit',
        discountMinor: 500,
        paidMinor: 1000,
        accountId: bankAccountId,
        items: [
          PurchaseItemInput(
            productId: productId,
            description: 'وحدتان',
            qtyMilli: 2000,
            unitCostMinor: 2000,
          ),
        ],
      );

      final purchaseId = await purchasesRepo.postPurchase(draft);
      final inv = (await db.query(
        'purchases',
        columns: ['subtotal_minor', 'total_minor'],
        where: 'id = ?',
        whereArgs: [purchaseId],
      )).first;
      expect(inv['subtotal_minor'], equals(4000));
      expect(inv['total_minor'], equals(3500));

      await expectJournalBalanced('PUR-$purchaseId');
    });

    test('voidPurchase reverses stock, cash, and posts balanced reversal entry', () async {
      final purchaseId = await purchasesRepo.postPurchase(
        PurchaseInvoiceInput(
          invoiceNumber: 'P-1003',
          partyId: supplierId,
          partyType: 'supplier',
          paymentMethod: 'cash',
          discountMinor: 0,
          paidMinor: 6000,
          accountId: bankAccountId,
          items: [
            PurchaseItemInput(
              productId: productId,
              description: '3 وحدات',
              qtyMilli: 3000,
              unitCostMinor: 2000,
            ),
          ],
        ),
      );

      await reversalService.voidPurchase(purchaseId);

      final purchase = (await db.query(
        'purchases',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [purchaseId],
      )).first;
      expect(purchase['status'], equals('void'));

      final prod = (await db.query(
        'products',
        columns: ['stock_milli'],
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(prod['stock_milli'], equals(0));

      final bal = Sqflite.firstIntValue(await db.rawQuery('''
        SELECT COALESCE(
          SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE -amount_minor END),
          0
        )
        FROM cash_transactions
      '''));
      expect(bal, equals(0));

      await expectJournalBalanced('VOID-PUR-$purchaseId');
    });

    test('rejects voidPurchase when stock is insufficient to reverse', () async {
      final purchaseId = await purchasesRepo.postPurchase(
        PurchaseInvoiceInput(
          invoiceNumber: 'P-1004',
          partyId: supplierId,
          partyType: 'supplier',
          paymentMethod: 'cash',
          discountMinor: 0,
          paidMinor: 6000,
          accountId: bankAccountId,
          items: [
            PurchaseItemInput(
              productId: productId,
              description: '3 وحدات',
              qtyMilli: 3000,
              unitCostMinor: 2000,
            ),
          ],
        ),
      );

      await db.update(
        'products',
        {'stock_milli': 1000},
        where: 'id = ?',
        whereArgs: [productId],
      );

      await expectLater(
        () => reversalService.voidPurchase(purchaseId),
        throwsA(isA<StateError>()),
      );

      final purchase = (await db.query(
        'purchases',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [purchaseId],
      )).first;
      expect(purchase['status'], equals('posted'));
    });
  });
}
