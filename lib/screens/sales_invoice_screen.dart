import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product.dart';
import '../repositories/products_repository.dart';
import '../repositories/sales_repository.dart';
import '../repositories/settings_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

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
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _employees = [];

  String _accountType = 'customer';
  String _paymentMethod = 'cash';
  String _partialPaymentMethod = 'cash';
  int? _selectedAccountId;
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

  Future<List<Map<String, dynamic>>> _safeQueryAccounts(Database db, String table) async {
    try {
      return await db.query(table, columns: ['id', 'name'], where: 'active = 1', orderBy: 'name COLLATE NOCASE ASC');
    } catch (_) {
      try {
        return await db.query(table, columns: ['id', 'name'], orderBy: 'name COLLATE NOCASE ASC');
      } catch (_) {
        return const [];
      }
    }
  }

  Future<void> _loadInitialData() async {
    final settings = SettingsRepository.instance.notifier.value;
    final db = await AppDatabase.instance.database;
    final products = await _productsRepo.getAll(includeInactive: false);
    final customers = await _safeQueryAccounts(db, 'customers');
    final suppliers = await _safeQueryAccounts(db, 'suppliers');
    final employees = await _safeQueryAccounts(db, 'employees');
    final countRows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM sales');
    final nextId = (countRows.first['next_id'] as int?) ?? 1;
    final baseNum = int.tryParse(settings.nextSalesNumber) ?? 10000;

    if (!mounted) return;
    setState(() {
      _availableProducts = products;
      _customers = customers;
      _suppliers = suppliers;
      _employees = employees;
      _invoiceNumber = '${settings.invoicePrefix}${baseNum + nextId}';
    });
  }

  List<Map<String, dynamic>> get _activeAccountList {
    switch (_accountType) {
      case 'supplier':
        return _suppliers;
      case 'employee':
        return _employees;
      case 'customer':
      default:
        return _customers;
    }
  }

  int get _subTotalMinor => _invoiceItems.fold<int>(0, (sum, item) => sum + item.lineTotalMinor);

  int get _discountMinor {
    final rawText = _discountCtrl.text.trim();
    if (rawText.isEmpty) return 0;
    if (_isDiscountPercent) {
      final pct = double.tryParse(rawText.replaceAll(',', '.')) ?? 0;
      if (pct <= 0) return 0;
      return ((_subTotalMinor * pct) / 100).round().clamp(0, _subTotalMinor);
    }
    try {
      final minor = AppFormatters.parseMoneyToMinor(rawText);
      return minor <= 0 ? 0 : minor.clamp(0, _subTotalMinor);
    } on FormatException {
      return 0;
    }
  }

  int get _totalMinor => (_subTotalMinor - _discountMinor).clamp(0, 1 << 50);

  int get _paidMinor {
    if (!_paidTouched) return _paymentMethod == 'credit' ? 0 : _totalMinor;
    final rawText = _paidCtrl.text.trim();
    if (rawText.isEmpty) return 0;
    try {
      return AppFormatters.parseMoneyToMinor(rawText).clamp(0, _totalMinor);
    } on FormatException {
      return 0;
    }
  }

  void _syncDefaultPaid() {
    if (_paymentMethod == 'credit') {
      if (!_paidTouched) _paidCtrl.text = '0.00';
    } else if (!_paidTouched) {
      _paidCtrl.text = AppFormatters.formatMoneyMinor(_totalMinor, showSymbol: false);
    }
  }

  void _addProductToInvoice(Product product, int qtyMilli) {
    final settings = SettingsRepository.instance.notifier.value;
    final idx = _invoiceItems.indexWhere((e) => e.productId == product.id);
    final nextQty = (idx >= 0 ? _invoiceItems[idx].qtyMilli : 0) + qtyMilli;

    if (settings.blockSaleOnZeroStock && nextQty > product.stockMilli) {
      _showSnack('تم منع البيع: الكمية المطلوبة تتجاوز الرصيد المتاح (${AppFormatters.formatQtyMilli(product.stockMilli)}).');
      return;
    }

    setState(() {
      if (idx >= 0) {
        final existing = _invoiceItems[idx];
        _invoiceItems[idx] = SaleItemInput(
          productId: existing.productId,
          description: existing.description,
          qtyMilli: nextQty,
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
      _syncDefaultPaid();
    });
  }

  Future<void> _editItemDialog(int index) async {
    final current = _invoiceItems[index];
    final qtyCtrl = TextEditingController(text: AppFormatters.formatQtyMilli(current.qtyMilli));
    final priceCtrl = TextEditingController(text: AppFormatters.formatMoneyMinor(current.unitPriceMinor, showSymbol: false));

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text('تعديل: ${current.description}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.black87),
              decoration: const InputDecoration(filled: true, fillColor: Colors.white, labelText: 'الكمية', labelStyle: TextStyle(color: Colors.black87)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.black87),
              decoration: const InputDecoration(filled: true, fillColor: Colors.white, labelText: 'سعر الوحدة', labelStyle: TextStyle(color: Colors.black87)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );

    final qtyText = qtyCtrl.text;
    final priceText = priceCtrl.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      qtyCtrl.dispose();
      priceCtrl.dispose();
    });

    if (ok != true || !mounted) return;
    final int qtyMilli;
    final int priceMinor;
    try {
      qtyMilli = AppFormatters.parseQtyToMilli(qtyText);
      priceMinor = AppFormatters.parseMoneyToMinor(priceText);
    } on FormatException {
      _showSnack('أدخل كمية أكبر من صفر وسعراً صحيحاً.');
      return;
    }

    if (qtyMilli <= 0 || priceMinor < 0) {
      _showSnack('أدخل كمية أكبر من صفر وسعراً صحيحاً.');
      return;
    }

    setState(() {
      _invoiceItems[index] = SaleItemInput(
        productId: current.productId,
        description: current.description,
        qtyMilli: qtyMilli,
        unitPriceMinor: priceMinor,
      );
      _syncDefaultPaid();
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
          return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('لا توجد أصناف نشطة في المخزون')));
        }
        return ListView.builder(
          itemCount: _availableProducts.length,
          itemBuilder: (_, i) {
            final p = _availableProducts[i];
            return ListTile(
              title: Text(p.name),
              subtitle: Text(
                'متاح: ${AppFormatters.formatQtyMilli(p.stockMilli)} | '
                'سعر: ${AppFormatters.formatMoneyMinor(p.sellPriceMinor, showSymbol: false)}',
              ),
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
    if (_paymentMethod == 'credit' && _paidMinor != _totalMinor && _selectedAccountId == null) {
      _showSnack('اختر حساباً (عميل / مورد / موظف) عند البيع الآجل.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final saleId = await _salesRepo.postSale(
        SaleInvoiceInput(
          invoiceNumber: _invoiceNumber,
          customerId: _accountType == 'customer' ? _selectedAccountId : null,
          partyType: _accountType,
          partyId: _selectedAccountId,
          paymentMethod: _paymentMethod,
          discountMinor: _discountMinor,
          paidMinor: _paidMinor,
          items: List<SaleItemInput>.from(_invoiceItems),
        ),
      );
      if (!mounted) return;
      _showSnack('تم اعتماد الفاتورة #$saleId وترحيل القيد بنجاح.');
      setState(() {
        _invoiceItems.clear();
        _discountCtrl.text = '0';
        _paidCtrl.clear();
        _paidTouched = false;
      });
      await _loadInitialData();
    } on InsufficientStockException catch (e) {
      if (!mounted) return;
      final req = e.requestedMilli;
      final avail = e.availableMilli;
      if (e.productId != null && req != null && avail != null) {
        _showSnack(
          'الكمية غير متوفرة للصنف #${e.productId}: '
          'المطلوب ${AppFormatters.formatQtyMilli(req)} والمتاح ${AppFormatters.formatQtyMilli(avail)}.',
        );
      } else {
        _showSnack(e.message);
      }
    } on DatabaseException catch (e) {
      if (!mounted) return;
      _showSnack(e.isUniqueConstraintError() ? 'رقم الفاتورة مستخدم مسبقاً.' : 'تعذر اعتماد الفاتورة في قاعدة البيانات.');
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

  InputDecoration _bottomFieldDecoration(String label) {
    return InputDecoration(
      filled: true,
      fillColor: Colors.white,
      labelText: label,
      labelStyle: const TextStyle(color: AppTheme.bgDark, fontWeight: FontWeight.w700),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = SettingsRepository.instance.notifier.value.currencySymbol;
    final accounts = _activeAccountList;
    return Scaffold(
      appBar: AppBar(title: Text('فاتورة مبيعات — $_invoiceNumber')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _paymentMethod,
                    dropdownColor: AppTheme.cardDark,
                    decoration: InputDecoration(filled: true, fillColor: AppTheme.cardDark, floatingLabelBehavior: FloatingLabelBehavior.always, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), labelText: 'نوع الدفع', labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('نقدي (الصندوق)')),
                      DropdownMenuItem(value: 'credit', child: Text('آجل')),
                      DropdownMenuItem(value: 'bank', child: Text('بنكي / تحويل')),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _paymentMethod = v ?? 'cash';
                        if (_paymentMethod == 'credit') {
                          _paidCtrl.text = '0.00';
                        } else {
                          _paidTouched = false;
                          _paidCtrl.text = AppFormatters.formatMoneyMinor(_totalMinor, showSymbol: false);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _accountType,
                    dropdownColor: AppTheme.cardDark,
                    decoration: InputDecoration(filled: true, fillColor: AppTheme.cardDark, floatingLabelBehavior: FloatingLabelBehavior.always, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), labelText: 'نوع الحساب', labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    items: const [
                      DropdownMenuItem(value: 'customer', child: Text('عميل')),
                      DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                      DropdownMenuItem(value: 'employee', child: Text('موظف')),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _accountType = v ?? 'customer';
                        _selectedAccountId = null;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          if (_paymentMethod == 'credit')
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: DropdownButtonFormField<String>(
                initialValue: _partialPaymentMethod,
                dropdownColor: AppTheme.cardDark,
                decoration: InputDecoration(filled: true, fillColor: AppTheme.cardDark, floatingLabelBehavior: FloatingLabelBehavior.always, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), labelText: 'طريقة الدفعة الجزئية', labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('كاش (الصندوق)')),
                  DropdownMenuItem(value: 'bank', child: Text('بنكي / تحويل')),
                ],
                onChanged: (v) => setState(() => _partialPaymentMethod = v ?? 'cash'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    initialValue: _selectedAccountId,
                    dropdownColor: AppTheme.cardDark,
                    decoration: InputDecoration(filled: true, fillColor: AppTheme.cardDark, floatingLabelBehavior: FloatingLabelBehavior.always, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), labelText: 'الحساب', labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(_accountType == 'customer' ? 'عميل نقدي' : (_accountType == 'supplier' ? 'مورد نقدي' : 'بدون حساب محدد')),
                      ),
                      ...accounts.map(
                        (a) => DropdownMenuItem<int?>(value: a['id'] as int, child: Text((a['name'] as String?) ?? '')),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedAccountId = val),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(tooltip: 'تحديث الحسابات', icon: const Icon(Icons.refresh), onPressed: _loadInitialData),
                const SizedBox(width: 4),
                FilledButton.icon(onPressed: _pickProductSheet, icon: const Icon(Icons.add), label: const Text('صنف')),
              ],
            ),
          ),
          Expanded(
            child: _invoiceItems.isEmpty
                ? const Center(child: Text('لا توجد بنود'))
                : ListView.separated(
                    itemCount: _invoiceItems.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _invoiceItems[i];
                      return ListTile(
                        title: Text(item.description),
                        subtitle: Text(
                          'كمية: ${AppFormatters.formatQtyMilli(item.qtyMilli)} × '
                          '${AppFormatters.formatMoneyMinor(item.unitPriceMinor, showSymbol: false)}',
                        ),
                        onTap: () => _editItemDialog(i),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'إنقاص الكمية',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () {
                                final nextQty = item.qtyMilli - 1000;
                                setState(() {
                                  if (nextQty <= 0) {
                                    _invoiceItems.removeAt(i);
                                  } else {
                                    _invoiceItems[i] = SaleItemInput(
                                      productId: item.productId,
                                      description: item.description,
                                      qtyMilli: nextQty,
                                      unitPriceMinor: item.unitPriceMinor,
                                    );
                                  }
                                  _syncDefaultPaid();
                                });
                              },
                            ),
                            IconButton(
                              tooltip: 'زيادة الكمية',
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () {
                                setState(() {
                                  _invoiceItems[i] = SaleItemInput(
                                    productId: item.productId,
                                    description: item.description,
                                    qtyMilli: item.qtyMilli + 1000,
                                    unitPriceMinor: item.unitPriceMinor,
                                  );
                                  _syncDefaultPaid();
                                });
                              },
                            ),
                            Text(AppFormatters.formatMoneyMinor(item.lineTotalMinor, showSymbol: false)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                setState(() {
                                  _invoiceItems.removeAt(i);
                                  _syncDefaultPaid();
                                });
                              },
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
                        style: const TextStyle(color: Colors.black87),
                        decoration: _bottomFieldDecoration('الخصم'),
                        onChanged: (_) => setState(() => _syncDefaultPaid()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(_isDiscountPercent ? '%' : 'مبلغ'),
                      selected: _isDiscountPercent,
                      onSelected: (v) => setState(() {
                        _isDiscountPercent = v;
                        _syncDefaultPaid();
                      }),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.black87),
                        decoration: _bottomFieldDecoration(
                          'المدفوع (${AppFormatters.formatMoneyMinor(_paidMinor, showSymbol: false)})',
                        ),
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
                    Text(
                      'الإجمالي: ${AppFormatters.formatMoneyMinor(_totalMinor, symbol: symbol)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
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
