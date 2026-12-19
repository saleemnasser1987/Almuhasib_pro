import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class LocalDB {
  static const String _productsKey = 'products_v1';
  static const String _salesKey = 'sales_v1';
  static const String _purchasesKey = 'purchases_v1';
  static const String _customersKey = 'customers_v1';
  static const String _suppliersKey = 'suppliers_v1';
  static const String _cashboxKey = 'cashbox_v1';
  static const String _expensesKey = 'expenses_v1';

  static Future<List<Map<String, dynamic>>> _getList(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> _saveList(String key, List<Map<String, dynamic>> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(list));
  }

  static String _nextSequentialId(List<Map<String, dynamic>> list, int startFrom) {
    int maxId = startFrom - 1;
    for (final item in list) {
      final parsed = int.tryParse((item['id'] ?? '').toString());
      if (parsed != null && parsed > maxId) {
        maxId = parsed;
      }
    }
    return (maxId + 1).toString();
  }

  // ===== الأصناف (المخزن) =====
  static Future<List<Map<String, dynamic>>> getProducts() => _getList(_productsKey);

  static Future<void> addProduct(Map<String, dynamic> product) async {
    final list = await getProducts();
    product['id'] = DateTime.now().millisecondsSinceEpoch.toString();
    list.insert(0, product);
    await _saveList(_productsKey, list);
  }

  static Future<void> updateProductStock(String name, double qtyDelta) async {
    final list = await getProducts();
    for (final p in list) {
      if (p['name'] == name) {
        p['qty'] = ((p['qty'] ?? 0) as num).toDouble() + qtyDelta;
        break;
      }
    }
    await _saveList(_productsKey, list);
  }

  // ===== المبيعات =====
  static Future<List<Map<String, dynamic>>> getSales() => _getList(_salesKey);

  static Future<String> getNextSalesNumber() async {
    final list = await getSales();
    return _nextSequentialId(list, 10000);
  }

  static Future<void> addSale(Map<String, dynamic> invoice) async {
    final list = await getSales();
    invoice['id'] = _nextSequentialId(list, 10000);
    invoice['date'] = DateTime.now().toIso8601String();
    list.insert(0, invoice);
    await _saveList(_salesKey, list);

    // إنقاص الكميات من المخزن
    final items = (invoice['items'] as List<dynamic>? ?? []);
    for (final it in items) {
      await updateProductStock(it['name'].toString(), -((it['qty'] as num).toDouble()));
    }

    // تحديث رصيد العميل إذا تم اختيار عميل وكان هناك مبلغ متبقٍ (آجل)
    final customerId = invoice['customerId']?.toString();
    final remaining = ((invoice['remaining'] ?? 0) as num).toDouble();
    if (customerId != null && customerId.isNotEmpty && remaining > 0) {
      await adjustCustomerBalance(customerId, remaining);
    }

    // إضافة المبلغ المدفوع فقط للصندوق
    final paidAmount = ((invoice['paid'] ?? invoice['total'] ?? 0) as num).toDouble();
    if (paidAmount > 0) {
      await addCashTransaction({
        'title': 'فاتورة مبيعات #${invoice['id']}',
        'amount': paidAmount,
        'type': 'in',
      });
    }
  }

  // ===== المشتريات =====
  static Future<List<Map<String, dynamic>>> getPurchases() => _getList(_purchasesKey);

  static Future<String> getNextPurchaseNumber() async {
    final list = await getPurchases();
    return _nextSequentialId(list, 5000);
  }

  static Future<void> addPurchase(Map<String, dynamic> invoice) async {
    final list = await getPurchases();
    invoice['id'] = _nextSequentialId(list, 5000);
    invoice['date'] = DateTime.now().toIso8601String();
    list.insert(0, invoice);
    await _saveList(_purchasesKey, list);

    // زيادة الكميات في المخزن
    final items = (invoice['items'] as List<dynamic>? ?? []);
    for (final it in items) {
      await updateProductStock(it['name'].toString(), ((it['qty'] as num).toDouble()));
    }

    // تحديث رصيد المورد إذا تم اختيار مورد وكان هناك مبلغ متبقٍ (آجل)
    final supplierId = invoice['supplierId']?.toString();
    final remaining = ((invoice['remaining'] ?? 0) as num).toDouble();
    if (supplierId != null && supplierId.isNotEmpty && remaining > 0) {
      await adjustSupplierBalance(supplierId, remaining);
    }

    // خصم المبلغ المدفوع فقط من الصندوق
    final paidAmount = ((invoice['paid'] ?? invoice['total'] ?? 0) as num).toDouble();
    if (paidAmount > 0) {
      await addCashTransaction({
        'title': 'فاتورة مشتريات #${invoice['id']}',
        'amount': paidAmount,
        'type': 'out',
      });
    }
  }

  // ===== العملاء =====
  static Future<List<Map<String, dynamic>>> getCustomers() => _getList(_customersKey);

  static Future<void> addCustomer(Map<String, dynamic> customer) async {
    final list = await getCustomers();
    customer['id'] = DateTime.now().millisecondsSinceEpoch.toString();
    customer['balance'] = ((customer['openingBalance'] ?? 0) as num).toDouble();
    list.insert(0, customer);
    await _saveList(_customersKey, list);
  }

  static Future<void> adjustCustomerBalance(String id, double delta) async {
    final list = await getCustomers();
    for (final c in list) {
      if (c['id'] == id) {
        c['balance'] = ((c['balance'] ?? 0) as num).toDouble() + delta;
        break;
      }
    }
    await _saveList(_customersKey, list);
  }

  static Future<void> deleteCustomer(String id) async {
    final list = await getCustomers();
    list.removeWhere((e) => e['id'] == id);
    await _saveList(_customersKey, list);
  }

  // ===== الموردين =====
  static Future<List<Map<String, dynamic>>> getSuppliers() => _getList(_suppliersKey);

  static Future<void> addSupplier(Map<String, dynamic> supplier) async {
    final list = await getSuppliers();
    supplier['id'] = DateTime.now().millisecondsSinceEpoch.toString();
    supplier['balance'] = ((supplier['openingBalance'] ?? 0) as num).toDouble();
    list.insert(0, supplier);
    await _saveList(_suppliersKey, list);
  }

  static Future<void> adjustSupplierBalance(String id, double delta) async {
    final list = await getSuppliers();
    for (final s in list) {
      if (s['id'] == id) {
        s['balance'] = ((s['balance'] ?? 0) as num).toDouble() + delta;
        break;
      }
    }
    await _saveList(_suppliersKey, list);
  }

  static Future<void> deleteSupplier(String id) async {
    final list = await getSuppliers();
    list.removeWhere((e) => e['id'] == id);
    await _saveList(_suppliersKey, list);
  }

  // ===== الصندوق =====
  static Future<List<Map<String, dynamic>>> getCashTransactions() => _getList(_cashboxKey);

  static Future<void> addCashTransaction(Map<String, dynamic> tx) async {
    final list = await getCashTransactions();
    tx['id'] = DateTime.now().millisecondsSinceEpoch.toString();
    tx['date'] = DateTime.now().toIso8601String();
    list.insert(0, tx);
    await _saveList(_cashboxKey, list);
  }

  static Future<double> getCashBalance() async {
    final list = await getCashTransactions();
    double balance = 0;
    for (final tx in list) {
      final amount = ((tx['amount'] ?? 0) as num).toDouble();
      balance += tx['type'] == 'out' ? -amount : amount;
    }
    return balance;
  }

  // ===== المصروفات =====
  static Future<List<Map<String, dynamic>>> getExpenses() => _getList(_expensesKey);

  static Future<void> addExpense(Map<String, dynamic> exp) async {
    final list = await getExpenses();
    exp['id'] = DateTime.now().millisecondsSinceEpoch.toString();
    exp['date'] = DateTime.now().toIso8601String();
    list.insert(0, exp);
    await _saveList(_expensesKey, list);

    await addCashTransaction({
      'title': 'مصروف: ${exp['title']}',
      'amount': (exp['amount'] as num).toDouble(),
      'type': 'out',
    });
  }

  // ===== ملخص حركة الشركة =====
  static Future<Map<String, double>> getCompanySummary() async {
    final sales = await getSales();
    final purchases = await getPurchases();
    final expenses = await getExpenses();
    final cash = await getCashBalance();
    final customers = await getCustomers();
    final suppliers = await getSuppliers();

    final totalSales = sales.fold<double>(0, (s, e) => s + ((e['total'] ?? 0) as num).toDouble());
    final totalPurchases = purchases.fold<double>(0, (s, e) => s + ((e['total'] ?? 0) as num).toDouble());
    final totalExpenses = expenses.fold<double>(0, (s, e) => s + ((e['amount'] ?? 0) as num).toDouble());
    final receivables = customers.fold<double>(0, (s, e) => s + ((e['balance'] ?? 0) as num).toDouble());
    final payables = suppliers.fold<double>(0, (s, e) => s + ((e['balance'] ?? 0) as num).toDouble());

    double cogs = 0;
    bool hasCogsData = false;
    for (final sale in sales) {
      final items = (sale['items'] as List<dynamic>? ?? []);
      for (final it in items) {
        if (it is Map && it['buyPrice'] != null) {
          hasCogsData = true;
          final bp = ((it['buyPrice'] ?? 0) as num).toDouble();
          final qty = ((it['qty'] ?? 0) as num).toDouble();
          cogs += bp * qty;
        }
      }
    }

    final netProfit = hasCogsData
        ? (totalSales - cogs - totalExpenses)
        : (totalSales - totalPurchases - totalExpenses);

    return {
      'sales': totalSales,
      'purchases': totalPurchases,
      'expenses': totalExpenses,
      'cash': cash,
      'receivables': receivables,
      'payables': payables,
      'netProfit': netProfit,
    };
  }
}
