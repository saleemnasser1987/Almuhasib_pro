import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/models/purchase_invoice.dart';
import 'package:almuhasib_pro/models/sale_invoice.dart';
import 'package:almuhasib_pro/repositories/purchases_repository.dart';
import 'package:almuhasib_pro/repositories/reports_repository.dart';
import 'package:almuhasib_pro/repositories/sales_repository.dart';
import 'package:almuhasib_pro/services/invoice_reversal_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('ReportsRepository', () {
    late AppDatabase appDb;
    late Database db;
    late PurchasesRepository purchasesRepo;
    late SalesRepository salesRepo;
    late InvoiceReversalService reversalService;
    late ReportsRepository reportsRepo;
    late int productId;
    late int supplierId;
    late int customerId;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      purchasesRepo = PurchasesRepository(database: appDb);
      salesRepo = SalesRepository(database: appDb);
      reversalService = InvoiceReversalService(database: appDb);
      reportsRepo = ReportsRepository(database: appDb);

      productId = await db.insert('products', {
        'name': 'صنف تقارير',
        'buy_price_minor': 2000,
        'sell_price_minor': 3500,
        'stock_milli': 0,
        'active': 1,
      });
      supplierId = await db.insert('suppliers', {
        'name': 'مورد تقارير',
        'active': 1,
      });
      customerId = await db.insert('customers', {
        'name': 'عميل تقارير',
        'active': 1,
      });
    });

    tearDown(() async {
      await appDb.close();
    });

    test('calculates summary from posted invoices and excludes voided sales', () async {
      // شراء 5 وحدات × 2000 = 10000
      await purchasesRepo.postPurchase(
        PurchaseInvoiceDraft(
          invoiceNumber: 'REP-P1',
          supplierId: supplierId,
          paidMinor: 10000,
          items: [
            PurchaseItemInput(
              productId: productId,
              description: '5 وحدات',
              qtyMilli: 5000,
              unitCostMinor: 2000,
            ),
          ],
        ),
      );

      // بيع 2 وحدة × 3500 = 7000 (التكلفة 4000، الربح 3000)
      final sale = await salesRepo.postSale(
        SaleInvoiceDraft(
          invoiceNumber: 'REP-S1',
          customerId: customerId,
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

      var summary = await reportsRepo.getCompanySummary();
      expect(summary.salesTotalMinor, equals(7000));
      expect(summary.purchasesTotalMinor, equals(10000));
      expect(summary.cogsMinor, equals(4000));
      expect(summary.netProfitMinor, equals(3000));
      expect(summary.cashBalanceMinor, equals(-3000));

      // إلغاء فاتورة البيع: يجب استبعادها من التقارير وعكس الصندوق
      await reversalService.voidSale(sale.saleId);

      summary = await reportsRepo.getCompanySummary();
      expect(summary.salesTotalMinor, equals(0));
      expect(summary.cogsMinor, equals(0));
      expect(summary.netProfitMinor, equals(0));
      expect(summary.cashBalanceMinor, equals(-10000));
    });

    test('getCashLedger computes running balance per row', () async {
      await salesRepo.postSale(
        SaleInvoiceDraft(
          invoiceNumber: 'REP-S2',
          customerId: customerId,
          paidMinor: 0,
          items: [],
        ),
      ).catchError((_) => const PostedSaleResult(
            saleId: 0,
            journalEntryId: 0,
            subtotalMinor: 0,
            discountMinor: 0,
            totalMinor: 0,
            paidMinor: 0,
          ));

      await db.insert('cash_transactions', {
        'direction': 'in',
        'amount_minor': 5000,
        'description': 'إيداع 1',
      });
      await db.insert('cash_transactions', {
        'direction': 'out',
        'amount_minor': 2000,
        'description': 'سحب 1',
      });
      await db.insert('cash_transactions', {
        'direction': 'in',
        'amount_minor': 1000,
        'description': 'إيداع 2',
      });

      final ledger = await reportsRepo.getCashLedger();
      expect(ledger.length, equals(3));
      expect(ledger[0].runningBalanceMinor, equals(5000));
      expect(ledger[1].runningBalanceMinor, equals(3000));
      expect(ledger[2].runningBalanceMinor, equals(4000));
    });
  });
}
