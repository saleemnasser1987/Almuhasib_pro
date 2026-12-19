import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product.dart';
import '../models/purchase_invoice.dart';
import '../repositories/products_repository.dart';
import '../repositories/purchases_repository.dart';
import '../theme/app_theme.dart';

class PurchaseInvoiceScreen extends StatefulWidget {
  const PurchaseInvoiceScreen({super.key});

  @override
  State<PurchaseInvoiceScreen> createState() => _PurchaseInvoiceScreenState();
}

class _PurchaseInvoiceScreenState extends State<PurchaseInvoiceScreen> {
  final _productsRepo = ProductsRepository();
  final _purchasesRepo = PurchasesRepository();
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController();

  final List<PurchaseItemInput> _items = [];
  List<Product> _products = [];
  List<Map<String, dynamic>> _suppliers = [];
  int? _selectedSupplierId;
  String _selectedSupplierName = 'مورد نقدي';
  String _invoiceNumber = 'PUR-5000';
  bool _paidTouched = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final products = await _productsRepo.getAll(includeInactive: false);
    final suppliers = await db.query(
      'suppliers',
      columns: ['id', 'name'],
      where: 'active = 1',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    final countRows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM purchases');
    final nextId = (countRows.first['next_id'] as int?) ?? 1;

    if (!mounted) return;
    setState(() {
      _products = products;
      _suppliers = suppliers;
      _invoiceNumber = 'PUR-${5000 + nextId}';
    });
  }

  int get _subTotalMinor => _items.fold<int>(0, (sum, e) => sum + e.lineTotalMinor);

  int get _discountMinor {
    final raw = double.tryParse(_discountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    if (raw <= 0) return 0;
    return (raw * 100).round().clamp(0, _subTotalMinor);
  }

  int get _totalMinor => (_subTotalMinor - _discountMinor).clamp(0, 1 << 50);

  int get _paidMinor {
    if (!_paidTouched) return _totalMinor;
    final raw = double.tryParse(_paidCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return (raw * 100).round().clamp(0, _totalMinor);
  }

  String _fmtMinor(int minor) => (minor / 100).toStringAsFixed(2);
  String _fmtMilli(int milli) => (milli / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  void _addProduct(Product product, int qtyMilli) {
    final idx = _items.indexWhere((e) => e.productId == product.id);
    setState(() {
      if (idx >= 0) {
        final existing = _items[idx];
        _items[idx] = PurchaseItemInput(
          productId: existing.productId,
          description: existing.description,
          qtyMilli: existing.qtyMilli + qtyMilli,
          unitCostMinor: existing.unitCostMinor,
        );
      } else {
        _items.add(
          PurchaseItemInput(
            productId: product.id!,
            description: product.name,
            qtyMilli: qtyMilli,
            unitCostMinor: product.buyPriceMinor,
          ),
        );
      }
      if (!_paidTouched) {
        _paidCtrl.text = _fmtMinor(_totalMinor);
      }
    });
  }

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
            child: Center(child: Text('لا توجد أصناف نشطة')),
          );
        }
        return ListView.builder(
          itemCount: _products.length,
          itemBuilder: (_, i) {
            final p = _products[i];
            return ListTile(
              title: Text(p.name),
              subtitle: Text('تكلفة حالية: ${_fmtMinor(p.buyPriceMinor)} | رصيد: ${_fmtMilli(p.stockMilli)}'),
              onTap: () {
                Navigator.pop(ctx);
                _addProduct(p, 1000);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _postPurchase() async {
    if (_submitting) return;
    if (_items.isEmpty) {
      _showSnack('أضف صنفاً واحداً على الأقل قبل اعتماد الفاتورة.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await _purchasesRepo.postPurchase(
        PurchaseInvoiceDraft(
          invoiceNumber: _invoiceNumber,
          supplierId: _selectedSupplierId,
          discountMinor: _discountMinor,
          paidMinor: _paidMinor,
          items: List<PurchaseItemInput>.from(_items),
        ),
      );
      if (!mounted) return;
      _showSnack('تم اعتماد المشتريات #${result.purchaseId} وترحيل القيد #${result.journalEntryId}.');
      setState(() {
        _items.clear();
        _discountCtrl.text = '0';
        _paidCtrl.clear();
        _paidTouched = false;
      });
      await _load();
    } on DatabaseException catch (e) {
      if (!mounted) return;
      _showSnack(
        e.isUniqueConstraintError()
            ? 'رقم الفاتورة مستخدم مسبقاً.'
            : 'تعذر اعتماد فاتورة المشتريات.',
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('تعذر اعتماد الفاتورة: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('فاتورة مشتريات — $_invoiceNumber')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    value: _selectedSupplierId,
                    decoration: const InputDecoration(labelText: 'المورد'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('مورد نقدي')),
                      ..._suppliers.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s['id'] as int,
                          child: Text((s['name'] as String?) ?? ''),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      final match = _suppliers.where((s) => s['id'] == val).toList();
                      setState(() {
                        _selectedSupplierId = val;
                        _selectedSupplierName =
                            match.isEmpty ? 'مورد نقدي' : (match.first['name'] as String);
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _pickProduct,
                  icon: const Icon(Icons.add),
                  label: const Text('صنف'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _items.isEmpty
                ? Center(child: Text('لا توجد بنود — $_selectedSupplierName'))
                : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _items[i];
                      return ListTile(
                        title: Text(item.description),
                        subtitle: Text(
                          'كمية: ${_fmtMilli(item.qtyMilli)} × ${_fmtMinor(item.unitCostMinor)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_fmtMinor(item.lineTotalMinor)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => setState(() => _items.removeAt(i)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            color: AppTheme.cardDark,
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'الخصم'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: 'المدفوع (${_fmtMinor(_paidMinor)})'),
                        onChanged: (_) {
                          _paidTouched = true;
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('الإجمالي: ${_fmtMinor(_totalMinor)}'),
                    FilledButton(
                      onPressed: _submitting ? null : _postPurchase,
                      child: Text(_submitting ? 'جاري الاعتماد...' : 'اعتماد الفاتورة'),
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
