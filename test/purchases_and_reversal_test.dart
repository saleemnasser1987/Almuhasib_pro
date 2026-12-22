import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/models/purchase_invoice.dart';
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

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      purchasesRepo = PurchasesRepository(database: appDb);
      reversalService = InvoiceReversalService(database: appDb);

      productId = await db.insert('products', {
        'name': 'صنف مشتريات',
        'buy_price_minor': 1000,
        'sell_price_minor': 2500,
        'stock_milli': 0,
        'active': 1,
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

      if (debit <= 0 || debit != credit) {
        // يظهر في سجل CI لتشخيص غياب القيد أو غياب الأسطر المرتبطة به
        // ignore: avoid_print
        print(
          'JOURNAL_DEBUG ref=$reference entries=$entryCount lines=$linesCount debit=$debit credit=$credit',
        );
      }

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
      final draft = PurchaseInvoiceDraft(
        invoiceNumber: 'P-1001',
        supplierId: supplierId,
        discountMinor: 0,
        paidMinor: 6000,
        items: [
          PurchaseItemInput(
            productId: productId,
            description: '3 وحدات',
            qtyMilli: 3000,
            unitCostMinor: 2000,
          ),
        ],
      );

      final result = await purchasesRepo.postPurchase(draft);
      expect(result.totalMinor, equals(6000));
      expect(result.paidMinor, equals(6000));

      final prod = (await db.query(
        'products',
        columns: ['stock_milli', 'buy_price_minor'],
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(prod['stock_milli'], equals(3000));
      expect(prod['buy_price_minor'], equals(2000));

      final cashRows = await db.query('cash_transactions');
      expect(cashRows.length, equals(1));
      expect(cashRows.first['direction'], equals('out'));
      expect(cashRows.first['amount_minor'], equals(6000));

      await expectJournalBalanced('PUR-P-1001');
    });

    test('posts credit purchase with discount and balances journal', () async {
      final draft = PurchaseInvoiceDraft(
        invoiceNumber: 'P-1002',
        supplierId: supplierId,
        discountMinor: 500,
        paidMinor: 1000,
        items: [
          PurchaseItemInput(
            productId: productId,
            description: 'وحدتان',
            qtyMilli: 2000,
            unitCostMinor: 2000,
          ),
        ],
      );

      final result = await purchasesRepo.postPurchase(draft);
      expect(result.subtotalMinor, equals(4000));
      expect(result.totalMinor, equals(3500));

      await expectJournalBalanced('PUR-P-1002');
    });

    test('voidPurchase reverses stock, cash, and posts balanced reversal entry', () async {
      final result = await purchasesRepo.postPurchase(
        PurchaseInvoiceDraft(
          invoiceNumber: 'P-1003',
          supplierId: supplierId,
          discountMinor: 0,
          paidMinor: 6000,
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

      await reversalService.voidPurchase(result.purchaseId);

      final purchase = (await db.query(
        'purchases',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [result.purchaseId],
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

      await expectJournalBalanced('VOID-PUR-P-1003');
    });

    test('rejects voidPurchase when stock is insufficient to reverse', () async {
      final result = await purchasesRepo.postPurchase(
        PurchaseInvoiceDraft(
          invoiceNumber: 'P-1004',
          supplierId: supplierId,
          discountMinor: 0,
          paidMinor: 6000,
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

      // محاكاة بيع جزء من الكمية المشتراة
      await db.update(
        'products',
        {'stock_milli': 1000},
        where: 'id = ?',
        whereArgs: [productId],
      );

      await expectLater(
        () => reversalService.voidPurchase(result.purchaseId),
        throwsA(isA<StateError>()),
      );

      final purchase = (await db.query(
        'purchases',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [result.purchaseId],
      )).first;
      expect(purchase['status'], equals('posted'));
    });
  });
}
```[span_2](start_span)[span_2](end_span)

---

### 2. `test/sales_and_reversal_test.dart`

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/models/sale_invoice.dart';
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

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      salesRepo = SalesRepository(database: appDb);
      reversalService = InvoiceReversalService(database: appDb);

      productId = await db.insert('products', {
        'name': 'صنف اختبار',
        'buy_price_minor': 2000,
        'sell_price_minor': 3500,
        'stock_milli': 10000, // 10 وحدات
        'active': 1,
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

      if (debit <= 0 || debit != credit) {
        // يظهر في سجل CI لتشخيص غياب القيد أو غياب الأسطر المرتبطة به
        // ignore: avoid_print
        print(
          'JOURNAL_DEBUG ref=$reference entries=$entryCount lines=$linesCount debit=$debit credit=$credit',
        );
      }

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
      final draft = SaleInvoiceDraft(
        invoiceNumber: 'S-1001',
        customerId: customerId,
        discountMinor: 0,
        paidMinor: 7000,
        items: [
          SaleItemInput(
            productId: productId,
            description: 'وحدتان',
            qtyMilli: 2000,
            unitPriceMinor: 3500,
          ),
        ],
      );

      final result = await salesRepo.postSale(draft);
      expect(result.totalMinor, equals(7000));
      expect(result.paidMinor, equals(7000));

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

      await expectJournalBalanced('SALE-S-1001');
    });

    test('posts credit sale with discount and balances journal', () async {
      final draft = SaleInvoiceDraft(
        invoiceNumber: 'S-1002',
        customerId: customerId,
        discountMinor: 500,
        paidMinor: 2000,
        items: [
          SaleItemInput(
            productId: productId,
            description: 'وحدة واحدة',
            qtyMilli: 1000,
            unitPriceMinor: 3500,
          ),
        ],
      );

      final result = await salesRepo.postSale(draft);
      expect(result.subtotalMinor, equals(3500));
      expect(result.totalMinor, equals(3000));

      await expectJournalBalanced('SALE-S-1002');
    });

    test('rejects sale when stock is insufficient without side effects', () async {
      final draft = SaleInvoiceDraft(
        invoiceNumber: 'S-1003',
        customerId: customerId,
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
      final result = await salesRepo.postSale(
        SaleInvoiceDraft(
          invoiceNumber: 'S-1004',
          customerId: customerId,
          discountMinor: 0,
          paidMinor: 7000,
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

      await reversalService.voidSale(result.saleId);

      final sale = (await db.query(
        'sales',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [result.saleId],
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

      await expectJournalBalanced('VOID-SALE-S-1004');
    });
  });
}
```[span_3](start_span)[span_3](end_span)
  
