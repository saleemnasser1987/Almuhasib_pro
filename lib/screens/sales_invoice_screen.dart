import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product.dart';
import '../models/sale_invoice.dart';
import '../repositories/products_repository.dart';
import '../repositories/sales_repository.dart';
import '../theme/app_theme.dart';

class SalesInvoiceScreen extends StatefulWidget {
  const SalesInvoiceScreen({super.key});

  @override
  State<SalesInvoiceScreen> createState() => _SalesInvoiceScreenState();
}

class _SalesInvoiceScreenState extends State<SalesInvoiceScreen> {
  final _productsRepo = ProductsRepository();
  final _salesRepo = SalesRepository();
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController();

  final List<SaleItemInput> _invoiceItems = [];
  List<Product> _availableProducts = [];
  List<Map<String, dynamic>> _customers = [];
  int? _selectedCustomerId;
  String _selectedCustomerName = 'عميل نقدي';
  String _invoiceNumber = 'INV-10000';
  bool _isDiscountPercent = false;
  bool _paidTouched = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final db = await AppDatabase.instance.database;
    final products = await _productsRepo.getAll(includeInactive: false);
    final customers = await db.query(
      'customers',
      columns: ['id', 'name'],
      where: 'active = 1',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    final countRows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM sales');
    final nextId = (countRows.first['next_id'] as int?) ?? 1;

    if (!mounted) return;
    setState(() {
      _availableProducts = products;
      _customers = customers;
      _invoiceNumber = 'INV-${10000 + nextId}';
    });
  }

  int get _subTotalMinor =>
      _invoiceItems.fold<int>(0, (sum, item) => sum + item.lineTotalMinor);

  int get _discountMinor {
    final raw = double.tryParse(_discountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    if (raw <= 0) return 0;
    if (_isDiscountPercent) {
      return ((_subTotalMinor * raw) / 100).round().clamp(0, _subTotalMinor);
    }
    return (raw * 100).round().clamp(0, _subTotalMinor);
  }

  int get _totalMinor => (_subTotalMinor - _discountMinor).clamp(0, 1 << 50);

  int get _paidMinor {
    if (!_paidTouched) {
      return _selectedCustomerId == null ? _totalMinor : _totalMinor;
    }
    final raw = double.tryParse(_paidCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return (raw * 100).round().clamp(0, _totalMinor);
  }

  String _fmtMinor(int minor) => (minor / 100).toStringAsFixed(2);
  String _fmtMilli(int milli) => (milli / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  void _addProductToInvoice(Product product, int qtyMilli) {
    final idx = _invoiceItems.indexWhere((e) => e.productId == product.id);
    setState(() {
      if (idx >= 0) {
        final existing = _invoiceItems[idx];
        _invoiceItems[idx] = SaleItemInput(
          productId: existing.productId,
          description: existing.description,
          qtyMilli: existing.qtyMilli + qtyMilli,
          unitPriceMinor: existing.unitPriceMinor,
        );
      } else {
        _invoiceItems.add(
          SaleItemInput(
            productId: product.id!,
            description: product.name,
            qtyMilli: qtyMilli,
            unitPriceMinor: product.sellPriceMinor,
          ),
        );
      }
      if (!_paidTouched) {
        _paidCtrl.text = _fmtMinor(_totalMinor);
      }
    });
  }

  Future<void> _pickProductSheet() async {
    await _loadInitialData();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (ctx) {
        if (_availableProducts.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا توجد أصناف نشطة في المخزون')),
          );
        }
        return ListView.builder(
          itemCount: _availableProducts.length,
          itemBuilder: (_, i) {
            final p = _availableProducts[i];
            return ListTile(
              title: Text(p.name),
              subtitle: Text('متاح: ${_fmtMilli(p.stockMilli)} | سعر: ${_fmtMinor(p.sellPriceMinor)}'),
              onTap: () {
                Navigator.pop(ctx);
                _addProductToInvoice(p, 1000);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _postSale() async {
    if (_submitting) return;
    if (_invoiceItems.isEmpty) {
      _showSnack('أضف صنفاً واحداً على الأقل قبل اعتماد الفاتورة.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await _salesRepo.postSale(
        SaleInvoiceDraft(
          invoiceNumber: _invoiceNumber,
          customerId: _selectedCustomerId,
          discountMinor: _discountMinor,
          paidMinor: _paidMinor,
          items: List<SaleItemInput>.from(_invoiceItems),
        ),
      );
      if (!mounted) return;
      _showSnack('تم اعتماد الفاتورة #${result.saleId} وترحيل القيد #${result.journalEntryId}.');
      setState(() {
        _invoiceItems.clear();
        _discountCtrl.text = '0';
        _paidCtrl.clear();
        _paidTouched = false;
      });
      await _loadInitialData();
    } on InsufficientStockException catch (e) {
      if (!mounted) return;
      _showSnack(
        'الكمية غير متوفرة للصنف #${e.productId}: المطلوب ${_fmtMilli(e.requestedMilli)} والمتاح ${_fmtMilli(e.availableMilli)}.',
      );
    } on DatabaseException catch (e) {
      if (!mounted) return;
      _showSnack(
        e.isUniqueConstraintError()
            ? 'رقم الفاتورة مستخدم مسبقاً.'
            : 'تعذر اعتماد الفاتورة في قاعدة البيانات.',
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
      appBar: AppBar(title: Text('فاتورة مبيعات — $_invoiceNumber')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    value: _selectedCustomerId,
                    decoration: const InputDecoration(labelText: 'العميل'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('عميل نقدي')),
                      ..._customers.map(
                        (c) => DropdownMenuItem<int?>(
                          value: c['id'] as int,
                          child: Text((c['name'] as String?) ?? ''),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      final match = _customers.where((c) => c['id'] == val).toList();
                      setState(() {
                        _selectedCustomerId = val;
                        _selectedCustomerName =
                            match.isEmpty ? 'عميل نقدي' : (match.first['name'] as String);
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _pickProductSheet,
                  icon: const Icon(Icons.add),
                  label: const Text('صنف'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _invoiceItems.isEmpty
                ? Center(child: Text('لا توجد بنود — $_selectedCustomerName'))
                : ListView.separated(
                    itemCount: _invoiceItems.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _invoiceItems[i];
                      return ListTile(
                        title: Text(item.description),
                        subtitle: Text(
                          'كمية: ${_fmtMilli(item.qtyMilli)} × ${_fmtMinor(item.unitPriceMinor)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_fmtMinor(item.lineTotalMinor)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => setState(() => _invoiceItems.removeAt(i)),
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
                    ChoiceChip(
                      label: Text(_isDiscountPercent ? '%' : 'مبلغ'),
                      selected: _isDiscountPercent,
                      onSelected: (v) => setState(() => _isDiscountPercent = v),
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
                      onPressed: _submitting ? null : _postSale,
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
