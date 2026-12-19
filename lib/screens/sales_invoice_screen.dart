import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class SalesInvoiceScreen extends StatefulWidget {
  const SalesInvoiceScreen({super.key});

  @override
  State<SalesInvoiceScreen> createState() => _SalesInvoiceScreenState();
}

class _SalesInvoiceScreenState extends State<SalesInvoiceScreen> {
  final List<Map<String, dynamic>> _invoiceItems = [];
  List<Map<String, dynamic>> _availableProducts = [];
  List<Map<String, dynamic>> _customers = [];
  String? _selectedCustomerId;
  String _selectedCustomerName = 'عميل نقدي';
  String _invoiceNumber = '10000';
  final _discountCtrl = TextEditingController(text: '0');
  bool _isDiscountPercent = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _discountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final products = await LocalDB.getProducts();
    final customers = await LocalDB.getCustomers();
    final nextNum = await LocalDB.getNextSalesNumber();
    if (!mounted) return;
    setState(() {
      _availableProducts = products;
      _customers = customers;
      _invoiceNumber = nextNum;
    });
  }

  double get _subTotal => _invoiceItems.fold(
        0,
        (sum, item) => sum + ((item['price'] as num).toDouble() * (item['qty'] as num).toDouble()),
      );

  double get _discountValue {
    final raw = double.tryParse(_discountCtrl.text) ?? 0;
    if (raw <= 0) return 0;
    if (_isDiscountPercent) {
      return (_subTotal * (raw / 100)).clamp(0, _subTotal);
    }
    return raw.clamp(0, _subTotal);
  }

  double get _finalTotal => (_subTotal - _discountValue).clamp(0, double.infinity);

  void _addProductToInvoice(Map<String, dynamic> product) {
    final name = product['name'].toString();
    final price = ((product['price'] ?? 0) as num).toDouble();
    final buyPrice = ((product['buyPrice'] ?? 0) as num).toDouble();
    final idx = _invoiceItems.indexWhere((e) => e['name'] == name);
    setState(() {
      if (idx >= 0) {
        _invoiceItems[idx]['qty'] = (_invoiceItems[idx]['qty'] as num).toDouble() + 1;
      } else {
        _invoiceItems.add({
          'name': name,
          'price': price,
          'buyPrice': buyPrice,
          'qty': 1.0,
        });
      }
    });
  }

  Future<void> _openProductPicker() async {
    await _loadInitialData();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        if (_availableProducts.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text('لا توجد أصناف في المخزن. أضف أصنافاً من قسم المخزن أولاً.'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: _availableProducts.length,
          separatorBuilder: (_, __) => const Divider(color: Colors.white12),
          itemBuilder: (_, i) {
            final p = _availableProducts[i];
            return ListTile(
              title: Text(p['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('المتوفر: ${p['qty'] ?? 0}  |  السعر: ${p['price'] ?? 0} ر.ي'),
              trailing: const Icon(Icons.add_circle, color: AppTheme.accentLight),
              onTap: () {
                _addProductToInvoice(p);
                Navigator.pop(ctx);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _saveInvoice({required bool quickSale}) async {
    if (_invoiceItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إضافة صنف واحد على الأقل للفاتورة')),
      );
      return;
    }

    final total = _finalTotal;
    double paid = total;

    if (!quickSale) {
      final paidCtrl = TextEditingController(text: total.toStringAsFixed(0));
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('إتمام عملية البيع'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('العميل: $_selectedCustomerName'),
              Text('الإجمالي المستحق: ${total.toStringAsFixed(0)} ر.ي'),
              const SizedBox(height: 12),
              TextField(
                controller: paidCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(
                  hintText: 'المبلغ المدفوع',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
              if (_selectedCustomerId == null)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'ملاحظة: العميل النقدي يجب أن يدفع المبلغ كاملاً.',
                    style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد وحفظ', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      paid = (double.tryParse(paidCtrl.text) ?? 0).clamp(0, total);
      paidCtrl.dispose();

      if (confirmed != true) return;
      if (_selectedCustomerId == null && paid < total) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اختر عميلاً محدداً لتسجيل مبلغ آجل')),
        );
        return;
      }
    }

    final remaining = (total - paid).clamp(0, double.infinity);

    await LocalDB.addSale({
      'customerId': _selectedCustomerId ?? '',
      'customerName': _selectedCustomerName,
      'items': List<Map<String, dynamic>>.from(_invoiceItems),
      'subtotal': _subTotal,
      'discount': _discountValue,
      'total': total,
      'paid': paid,
      'remaining': remaining,
      'quickSale': quickSale,
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          quickSale
              ? 'تم حفظ الفاتورة (بيع سريع) وتحديث المخزن والصندوق'
              : remaining > 0
                  ? 'تم الحفظ. المتبقي الآجل على $_selectedCustomerName: ${remaining.toStringAsFixed(0)} ر.ي'
                  : 'تم إتمام عملية البيع وحفظ الفاتورة بنجاح',
        ),
      ),
    );

    setState(() {
      _invoiceItems.clear();
      _discountCtrl.text = '0';
    });
    await _loadInitialData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('فاتورة مبيعات  |  $_invoiceNumber'),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2),
            tooltip: 'اختيار صنف من المخزن',
            onPressed: _openProductPicker,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _selectedCustomerId,
                    dropdownColor: AppTheme.cardDark,
                    decoration: const InputDecoration(
                      hintText: 'اختر العميل',
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('عميل نقدي', style: TextStyle(color: Colors.white)),
                      ),
                      ..._customers.map(
                        (c) => DropdownMenuItem<String?>(
                          value: c['id'].toString(),
                          child: Text(
                            c['name'].toString(),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedCustomerId = val;
                        if (val == null) {
                          _selectedCustomerName = 'عميل نقدي';
                        } else {
                          final found = _customers.firstWhere((e) => e['id'].toString() == val);
                          _selectedCustomerName = found['name'].toString();
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                  onPressed: _openProductPicker,
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: const Text('صنف', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
          Container(
            color: AppTheme.accentBlue.withValues(alpha: 0.35),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: const Row(
              children: [
                Expanded(flex: 3, child: Text('الصنف', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text('السعر', textAlign: TextAlign.center)),
                Expanded(child: Text('الكمية', textAlign: TextAlign.center)),
                Expanded(child: Text('الإجمالي', textAlign: TextAlign.end)),
              ],
            ),
          ),
          Expanded(
            child: _invoiceItems.isEmpty
                ? const Center(
                    child: Text(
                      'لا توجد أصناف في الفاتورة\nاضغط على زر "صنف" لاختيار صنف من المخزن',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60),
                    ),
                  )
                : ListView.builder(
                    itemCount: _invoiceItems.length,
                    itemBuilder: (_, i) {
                      final it = _invoiceItems[i];
                      final price = (it['price'] as num).toDouble();
                      final qty = (it['qty'] as num).toDouble();
                      return ListTile(
                        title: Row(
                          children: [
                            Expanded(flex: 3, child: Text(it['name'].toString())),
                            Expanded(child: Text(price.toStringAsFixed(0), textAlign: TextAlign.center)),
                            Expanded(child: Text(qty.toStringAsFixed(0), textAlign: TextAlign.center)),
                            Expanded(
                              child: Text(
                                (price * qty).toStringAsFixed(0),
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () => setState(() => _invoiceItems.removeAt(i)),
                        ),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _discountCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.black87),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: _isDiscountPercent ? 'نسبة الخصم %' : 'مبلغ الخصم',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(_isDiscountPercent ? 'خصم %' : 'خصم مبلغ'),
                      selected: _isDiscountPercent,
                      onSelected: (v) => setState(() => _isDiscountPercent = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('الإجمالي: ${_subTotal.toStringAsFixed(0)} ر.ي'),
                    Text(
                      'بعد الخصم: ${_finalTotal.toStringAsFixed(0)} ر.ي',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentLight),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
                        onPressed: () => _saveInvoice(quickSale: true),
                        child: const Text('بيع سريع', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                        onPressed: () => _saveInvoice(quickSale: false),
                        child: const Text('إتمام عملية البيع', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
