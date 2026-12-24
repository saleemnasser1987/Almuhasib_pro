import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/repositories/purchases_repository.dart';
import 'package:almuhasib_pro/repositories/reports_repository.dart';
import 'package:almuhasib_pro/repositories/sales_repository.dart';
import 'package:almuhasib_pro/services/invoice_reversal_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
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
    late int groupId;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      purchasesRepo = PurchasesRepository(appDatabase: appDb);
      salesRepo = SalesRepository(appDatabase: appDb);
      reversalService = InvoiceReversalService(appDatabase: appDb);
      reportsRepo = ReportsRepository(appDatabase: appDb);

      // ✅ إصلاح المجموعة: أنشئها أولاً، لأن الصنف لا يقبل بدونها
      groupId = await db.insert('product_groups', {
        'code': '001',
        'name': 'عام',
        'next_item_seq': 0,
        'active': 1,
      });

      productId = await db.insert('products', {
        'group_id': groupId, // ✅ كان 1 ثابتاً
        'sku': '001-0001',
        'name': 'صنف تقارير',
        'sell_price_minor': 3500,
        'stock_milli': 0,
        'active': 1,
        'last_cost_minor': 2000,
        'avg_cost_minor': 2000,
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
      await purchasesRepo.postPurchase(
        PurchaseInvoiceInput(
          invoiceNumber: 'REP-P1',
          partyId: supplierId, partyType: 'supplier',
          paymentMethod: 'cash',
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

      final saleId = await salesRepo.postSale(
        SaleInvoiceInput(
          invoiceNumber: 'REP-S1',
          partyId: customerId, partyType: 'customer',
          paymentMethod: 'cash',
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

      final postedSales = await reportsRepo.getPostedSales();
      expect(postedSales.length, equals(1));

      final postedPurchases = await reportsRepo.getPostedPurchases();
      expect(postedPurchases.length, equals(1));

      await reversalService.voidSale(saleId);

      final salesAfterVoid = await reportsRepo.getPostedSales();
      expect(salesAfterVoid.isEmpty, isTrue);
    });

    test('getInventoryStock returns inserted product', () async {
      final stock = await reportsRepo.getInventoryStock();
      expect(stock.length, equals(1));
    });
  });
};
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
    late int groupId;

    setUp(() async {
      appDb = await AppDatabase.openInMemoryForTesting();
      db = await appDb.database;
      purchasesRepo = PurchasesRepository(appDatabase: appDb);
      salesRepo = SalesRepository(appDatabase: appDb);
      reversalService = InvoiceReversalService(appDatabase: appDb);
      reportsRepo = ReportsRepository(appDatabase: appDb);

      // ✅ الإصلاح: أنشئ المجموعة أولاً، لأن الصنف لا يقبل بدونها
      groupId = await db.insert('product_groups', {
        'code': '001',
        'name': 'عام',
        'next_item_seq': 0,
        'active': 1,
      });

      productId = await db.insert('products', {
        'group_id': groupId, // ✅ كان 1 ثابتاً، صار الرقم الراجع من المجموعة
        'sku': '001-0001',
        'name': 'صنف تقارير',
        'sell_price_minor': 3500,
        'stock_milli': 0,
        'active': 1,
        'last_cost_minor': 2000,
        'avg_cost_minor': 2000,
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
      await purchasesRepo.postPurchase(
        PurchaseInvoiceInput(
          invoiceNumber: 'REP-P1',
          partyId: supplierId, partyType: 'supplier',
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

      final saleId = await salesRepo.postSale(
        SaleInvoiceInput(
          invoiceNumber: 'REP-S1',
          partyId: customerId, partyType: 'customer',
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

      final postedSales = await reportsRepo.getPostedSales();
      expect(postedSales.length, equals(1));

      final postedPurchases = await reportsRepo.getPostedPurchases();
      expect(postedPurchases.length, equals(1));

      await reversalService.voidSale(saleId);

      final salesAfterVoid = await reportsRepo.getPostedSales();
      expect(salesAfterVoid.isEmpty, isTrue);
    });

    test('getInventoryStock returns inserted product', () async {
      final stock = await reportsRepo.getInventoryStock();
      expect(stock.length, equals(1));
    });
  });
}
