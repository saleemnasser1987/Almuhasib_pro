import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class PurchaseInvoiceScreen extends StatefulWidget {
  const PurchaseInvoiceScreen({super.key});

  @override
  State<PurchaseInvoiceScreen> createState() => _PurchaseInvoiceScreenState();
}

class _PurchaseInvoiceScreenState extends State<PurchaseInvoiceScreen> {
  final List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _suppliers = [];
  String? _selectedSupplierId;
  String _selectedSupplierName = 'مورد نقدي';
  String _invoiceNumber = '5000';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await LocalDB.getProducts();
    final s = await LocalDB.getSuppliers();
    final nextNum = await LocalDB.getNextPurchaseNumber();
    if (!mounted) return;
    setState(() {
      _products = p;
      _suppliers = s;
      _invoiceNumber = nextNum;
    });
  }

  double get _total => _items.fold(
        0,
        (sum, e) => sum + ((e['buyPrice'] as num).toDouble() * (e['qty'] as num).toDouble()),
      );

  Future<void> _pickProduct() async {
    await _load();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (ctx) {
        if (_products.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا توجد أصناف مسجلة بعد')),
          );
        }
        return ListView.builder(
          itemCount: _products.length,
          itemBuilder: (_, i) {
            final prod = _products[i];
            return ListTile(
              title: Text(prod['name'] ?? ''),
              subtitle: Text('سعر الشراء: ${prod['buyPrice'] ?? 0} ر.ي'),
              onTap: () {
                setState(() {
                  _items.add({
                    'name': prod['name'],
                    'buyPrice': ((prod['buyPrice'] ?? 0) as num).toDouble(),
                    'qty': 1.0,
                  });
                });
                Navigator.pop(ctx);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _completePurchase() async {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف أصنافاً أولاً')),
      );
      return;
    }

    await LocalDB.addPurchase({
      'supplierId': _selectedSupplierId ?? '',
      'supplierName': _selectedSupplierName,
      'items': List<Map<String, dynamic>>.from(_items),
      'total': _total,
      'paid': _total,
      'remaining': 0.0,
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إتمام عملية الشراء وتحديث المخزن والصندوق')),
    );
    setState(() => _items.clear());
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('فاتورة مشتريات  |  $_invoiceNumber')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: _selectedSupplierId,
                    dropdownColor: AppTheme.cardDark,
                    decoration: const InputDecoration(
                      hintText: 'اختر المورد',
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('مورد نقدي', style: TextStyle(color: Colors.white)),
                      ),
                      ..._suppliers.map(
                        (s) => DropdownMenuItem<String?>(
                          value: s['id'].toString(),
                          child: Text(s['name'].toString(), style: const TextStyle(color: Colors.white)),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedSupplierId = val;
                        if (val == null) {
                          _selectedSupplierName = 'مورد نقدي';
                        } else {
                          final found = _suppliers.firstWhere((e) => e['id'].toString() == val);
                          _selectedSupplierName = found['name'].toString();
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
                  onPressed: _pickProduct,
                  child: const Text('+ صنف', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
          Expanded(
            child: _items.isEmpty
                ? const Center(child: Text('أضف أصنافاً لفاتورة المشتريات'))
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final it = _items[i];
                      return ListTile(
                        title: Text(it['name'].toString()),
                        subtitle: Text('الكمية: ${it['qty']} × ${it['buyPrice']} ر.ي'),
                        trailing: Text('${((it['qty'] as num) * (it['buyPrice'] as num)).toStringAsFixed(0)} ر.ي'),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text('الإجمالي: ${_total.toStringAsFixed(0)} ر.ي',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentBlue,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _completePurchase,
                    child: const Text('إتمام عملية الشراء',
                        style: TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
