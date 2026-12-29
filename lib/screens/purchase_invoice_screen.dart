import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../models/product.dart';
import '../repositories/products_repository.dart';
import '../repositories/purchases_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/quick_add_sheets.dart';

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
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _bankAccounts = [];

  String _accountType = 'supplier';
  String _paymentMethod = 'cash';
  String _partialPaymentMethod = 'cash';
  int? _selectedAccountId;
  int? _selectedBankAccountId;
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

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final products = await _productsRepo.getAll(includeInactive: false);
    final suppliers = await _safeQueryAccounts(db, 'suppliers');
    final customers = await _safeQueryAccounts(db, 'customers');
    final employees = await _safeQueryAccounts(db, 'employees');
    final bankAccounts = await db.query(
      'accounts',
      columns: ['id', 'name'],
      where: "code LIKE 'BANK-%' OR code LIKE 'CASH-%' OR code LIKE 'WALLET-%' "
          "OR code IN ('1010','1015')",
      orderBy: 'name ASC',
    );
    final countRows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) + 1 AS next_id FROM purchases');
    final nextId = (countRows.first['next_id'] as int?) ?? 1;

    if (!mounted) return;
    setState(() {
      _products = products;
      _suppliers = suppliers;
      _customers = customers;
      _employees = employees;
      _bankAccounts = bankAccounts;
      _invoiceNumber = 'PUR-${5000 + nextId}';
      if (_selectedAccountId != null &&
          !_activeAccountList.any((a) => a['id'] == _selectedAccountId)) {
        _selectedAccountId = null;
      }
      if (_selectedBankAccountId != null &&
          !_bankAccounts.any((a) => a['id'] == _selectedBankAccountId)) {
        _selectedBankAccountId = null;
      }
    });
  }

  List<Map<String, dynamic>> get _activeAccountList {
    switch (_accountType) {
      case 'customer':
        return _customers;
      case 'employee':
        return _employees;
      case 'supplier':
      default:
        return _suppliers;
    }
  }

  int get _subTotalMinor => _items.fold<int>(0, (sum, e) => sum + e.lineTotalMinor);

  int get _discountMinor {
    final raw = double.tryParse(_discountCtrl.text.trim().replaceAll(',', '')) ?? 0;
    if (raw <= 0) return 0;
    return (raw * 100).round().clamp(0, _subTotalMinor);
  }

  int get _totalMinor => (_subTotalMinor - _discountMinor).clamp(0, 1 << 50);

  int get _paidMinor {
    if (!_paidTouched) return _paymentMethod == 'credit' ? 0 : _totalMinor;
    final raw = double.tryParse(_paidCtrl.text.trim().replaceAll(',', '')) ?? 0;
    return (raw * 100).round().clamp(0, _totalMinor);
  }

  String _fmtMinor(int minor) => amountText((minor / 100), 2);
  String _fmtMilli(int milli) {
    final qty = milli / 1000;
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(3);
  }

  void _syncDefaultPaid() {
    if (_paymentMethod == 'credit') {
      if (!_paidTouched) _paidCtrl.text = '0.00';
    } else if (!_paidTouched) {
      _paidCtrl.text = _fmtMinor(_totalMinor);
    }
  }

  void _addProduct(Product product, int qtyMilli) {
    if (product.id == null) return;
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
            unitCostMinor: product.avgCostMinor,
          ),
        );
      }
      _syncDefaultPaid();
    });
  }

  Future<void> _editItemDialog(int index) async {
    final current = _items[index];
    final qtyCtrl = TextEditingController(text: _fmtMilli(current.qtyMilli));
    final costCtrl = TextEditingController(text: _fmtMinor(current.unitCostMinor));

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
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(filled: true, fillColor: Color(0xFF1F474D), labelText: 'الكمية', labelStyle: TextStyle(color: Colors.white)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: costCtrl, inputFormatters: [ThousandsFormatter()],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(filled: true, fillColor: Color(0xFF1F474D), labelText: 'تكلفة الوحدة', labelStyle: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );

    final qtyVal = double.tryParse(qtyCtrl.text.trim().replaceAll(',', '')) ?? 0;
    final costVal = double.tryParse(costCtrl.text.trim().replaceAll(',', '')) ?? 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      qtyCtrl.dispose();
      costCtrl.dispose();
    });

    if (ok != true || !mounted) return;
    final qtyMilli = (qtyVal * 1000).round();
    final costMinor = (costVal * 100).round();
    if (qtyMilli <= 0 || costMinor < 0) {
      _showSnack('أدخل كمية أكبر من صفر وتكلفة صحيحة.');
      return;
    }

    setState(() {
      _items[index] = PurchaseItemInput(
        productId: current.productId,
        description: current.description,
        qtyMilli: qtyMilli,
        unitCostMinor: costMinor,
      );
      _syncDefaultPaid();
    });
  }

  Future<void> _pickProduct() async {
    final picked = await showProductPickerSheet(context, isPurchase: true);
    if (picked == null || !mounted) return;
    _addProduct(picked.product, picked.qtyMilli);
  }

  Future<void> _quickAddProduct() async {
    final created = await showQuickAddProductSheet(context);
    if (created == null || created.id == null || !mounted) return;
    await _load();
    if (!mounted) return;
    _addProduct(created, created.stockMilli > 0 ? created.stockMilli : 1000);
  }

  Future<void> _quickAddParty() async {
    final party = await showPartyPickerSheet(
      context,
      accountType: _accountType,
    );
    if (party == null || party['id'] == null || !mounted) return;
    await _load();
    if (!mounted) return;
    setState(() {
      _selectedAccountId = party['id'] as int;
    });
    _showSnack('تم اختيار ${(party['name'] as String?) ?? ''}');
  }

  Future<void> _postPurchase() async {
    if (_submitting) return;
    if (_items.isEmpty) {
      _showSnack('أضف صنفاً واحداً على الأقل قبل اعتماد الفاتورة.');
      return;
    }
    if (_paymentMethod == 'credit' && _paidMinor != _totalMinor && _selectedAccountId == null) {
      _showSnack('اختر حساباً (مورد / عميل / موظف) عند الشراء الآجل.');
      return;
    }

    final effectiveMethod = _paymentMethod == 'credit'
        ? _partialPaymentMethod
        : _paymentMethod;
    if (_paidMinor > 0 &&
        (effectiveMethod == 'cash' || effectiveMethod == 'bank') &&
        _selectedBankAccountId == null) {
      _showSnack('⚠️ لازم تختار البنك أو الصندوق، لا يمكن حفظ الفاتورة بدونه');
      return;
    }

    if (_paidMinor > 0 &&
        (effectiveMethod == 'cash' || effectiveMethod == 'bank') &&
        _selectedBankAccountId != null) {
      final dbCheck = await AppDatabase.instance.database;
      final balRows = await dbCheck.rawQuery(
        "SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount_minor ELSE -amount_minor END), 0) as bal "
        "FROM cash_transactions WHERE account_id = ?",
        [_selectedBankAccountId],
      );
      final balance = (balRows.first['bal'] as int? ?? 0);
      if (_paidMinor > balance) {
        if (!mounted) return;
        final proceed = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('الرصيد لا يكفي'),
            content: Text(
              'رصيد الحساب المختار: ${amountText((balance / 100), 2)} ر.ي\n'
              'المبلغ المطلوب دفعه الآن: ${amountText((_paidMinor / 100), 2)} ر.ي\n'
              'هل تريد المتابعة؟',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('إلغاء')),
              ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('متابعة')),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }

    setState(() => _submitting = true);
    try {
      final purchaseId = await _purchasesRepo.postPurchase(
        PurchaseInvoiceInput(
          invoiceNumber: _invoiceNumber,
          partyType: _accountType,
          partyId: _selectedAccountId,
          paymentMethod: _paymentMethod,
          partialPaymentMethod: _partialPaymentMethod,
          accountId: _selectedBankAccountId,
          discountMinor: _discountMinor,
          paidMinor: _paidMinor,
          items: List<PurchaseItemInput>.from(_items),
        ),
      );
      if (!mounted) return;
      _showSnack('تم اعتماد المشتريات #$purchaseId وترحيل القيد بنجاح.');
      setState(() {
        _items.clear();
        _discountCtrl.text = '0';
        _paidCtrl.clear();
        _paidTouched = false;
        _selectedBankAccountId = null;
      });
      await _load();
    } on DatabaseException catch (e) {
      if (!mounted) return;
      _showSnack(e.isUniqueConstraintError() ? 'رقم الفاتورة مستخدم مسبقاً.' : 'تعذر اعتماد فاتورة المشتريات.');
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
      fillColor: Color(0xFF1F474D),
      labelText: label,
      labelStyle: const TextStyle(color: AppTheme.bgDark, fontWeight: FontWeight.w700),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _activeAccountList;
    final selectedAccountValid = _selectedAccountId == null ||
        accounts.any((a) => a['id'] == _selectedAccountId);
    final dropdownAccountId = selectedAccountValid ? _selectedAccountId : null;

    final selectedBankValid = _selectedBankAccountId == null ||
        _bankAccounts.any((a) => a['id'] == _selectedBankAccountId);
    final dropdownBankAccountId = selectedBankValid ? _selectedBankAccountId : null;

    return Scaffold(
      appBar: AppBar(title: Text('فاتورة مشتريات — $_invoiceNumber')),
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
                          _paidCtrl.text = _fmtMinor(_totalMinor);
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
                      DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                      DropdownMenuItem(value: 'customer', child: Text('عميل')),
                      DropdownMenuItem(value: 'employee', child: Text('موظف')),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _accountType = v ?? 'supplier';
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
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    initialValue: dropdownAccountId,
                    dropdownColor: AppTheme.cardDark,
                    decoration: InputDecoration(filled: true, fillColor: AppTheme.cardDark, floatingLabelBehavior: FloatingLabelBehavior.always, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), labelText: 'الحساب', labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(_accountType == 'supplier' ? 'مورد نقدي' : (_accountType == 'customer' ? 'عميل نقدي' : 'بدون حساب محدد')),
                      ),
                      ...accounts.map(
                        (a) => DropdownMenuItem<int?>(value: a['id'] as int, child: Text((a['name'] as String?) ?? '')),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedAccountId = val),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(tooltip: 'تحديث الحسابات', icon: const Icon(Icons.refresh), onPressed: _load),
              ],
            ),
          ),
          if (_paymentMethod != 'credit' || _paidMinor > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: DropdownButtonFormField<int?>(
                initialValue: dropdownBankAccountId,
                dropdownColor: AppTheme.cardDark,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppTheme.cardDark,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  labelText: 'البنك / الصندوق * إجباري',
                  labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('اختر البنك / الصندوق...'),
                  ),
                  ..._bankAccounts.map(
                    (a) => DropdownMenuItem<int?>(
                      value: a['id'] as int,
                      child: Text((a['name'] as String?) ?? ''),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _selectedBankAccountId = val),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _pickProduct,
                    icon: const Icon(Icons.grid_view),
                    label: const Text('قائمة الأصناف'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _quickAddProduct,
                    icon: const Icon(Icons.add),
                    label: const Text('صنف جديد'),
                    style: FilledButton.styleFrom(backgroundColor: Colors.green),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _quickAddParty,
                    icon: const Icon(Icons.person_add),
                    label: Text(
                      _accountType == 'supplier'
                          ? 'مورد جديد'
                          : _accountType == 'customer'
                              ? 'عميل جديد'
                              : 'موظف جديد',
                    ),
                    style: FilledButton.styleFrom(backgroundColor: Colors.orange),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _items.isEmpty
                ? const Center(child: Text('لا توجد بنود'))
                : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _items[i];
                      return ListTile(
                        title: Text(item.description),
                        subtitle: Text('كمية: ${_fmtMilli(item.qtyMilli)} × ${_fmtMinor(item.unitCostMinor)}'),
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
                                    _items.removeAt(i);
                                  } else {
                                    _items[i] = PurchaseItemInput(
                                      productId: item.productId,
                                      description: item.description,
                                      qtyMilli: nextQty,
                                      unitCostMinor: item.unitCostMinor,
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
                                  _items[i] = PurchaseItemInput(
                                    productId: item.productId,
                                    description: item.description,
                                    qtyMilli: item.qtyMilli + 1000,
                                    unitCostMinor: item.unitCostMinor,
                                  );
                                  _syncDefaultPaid();
                                });
                              },
                            ),
                            Text(_fmtMinor(item.lineTotalMinor)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                setState(() {
                                  _items.removeAt(i);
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
                        controller: _discountCtrl, inputFormatters: [ThousandsFormatter()],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white),
                        decoration: _bottomFieldDecoration('الخصم'),
                        onChanged: (_) => setState(() => _syncDefaultPaid()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _paidCtrl, inputFormatters: [ThousandsFormatter()],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white),
                        decoration: _bottomFieldDecoration('المدفوع (${_fmtMinor(_paidMinor)})'),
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
                    Text('الإجمالي: ${_fmtMinor(_totalMinor)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    FilledButton(onPressed: _submitting ? null : _postPurchase, child: Text(_submitting ? 'جاري الاعتماد...' : 'اعتماد الفاتورة')),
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
