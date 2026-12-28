import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import '../models/product.dart';
import '../models/product_group.dart';
import '../repositories/parties_repository.dart';
import '../repositories/product_groups_repository.dart';
import '../repositories/products_repository.dart';

// ============ 1) إضافة صنف سريع ============
Future<Product?> showQuickAddProductSheet(BuildContext context) async {
  return showModalBottomSheet<Product?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _QuickAddProductSheet(),
  );
}

class _QuickAddProductSheet extends StatefulWidget {
  const _QuickAddProductSheet();
  @override
  State<_QuickAddProductSheet> createState() => _QuickAddProductSheetState();
}

class _QuickAddProductSheetState extends State<_QuickAddProductSheet> {
  final _nameCtrl = TextEditingController();
  final _buyCtrl = TextEditingController(text: '0');
  final _sellCtrl = TextEditingController(text: '0');
  final _qtyCtrl = TextEditingController(text: '1');
  final _sell2Ctrl = TextEditingController(text: '0');
  final _sell3Ctrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  bool _showMore = false;
  bool _isService = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _buyCtrl.dispose();
    _sellCtrl.dispose();
    _qtyCtrl.dispose();
    _sell2Ctrl.dispose();
    _sell3Ctrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _minor(String v) =>
      ((double.tryParse(v.trim().replaceAll(',', '')) ?? 0) * 100).round();
  int _milli(String v) =>
      ((double.tryParse(v.trim().replaceAll(',', '')) ?? 0) * 1000).round();

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ادخل اسم الصنف')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final groupId = await ProductGroupsRepository().ensureDefaultGroup();
      final product = Product(
        groupId: groupId,
        name: _nameCtrl.text.trim(),
        lastCostMinor: _minor(_buyCtrl.text),
        avgCostMinor: _minor(_buyCtrl.text),
        sellPriceMinor: _minor(_sellCtrl.text),
        sellPrice2Minor: _minor(_sell2Ctrl.text),
        sellPrice3Minor: _minor(_sell3Ctrl.text),
        stockMilli: _isService ? 0 : _milli(_qtyCtrl.text),
        isService: _isService,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      final id = await ProductsRepository().createWithOpeningStock(product);
      if (!mounted) return;
      Navigator.of(context).pop(product.copyWith(id: id));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          left: 16,
          right: 16,
          top: 16,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF17393E), Color(0xFF0F2A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'إضافة صنف جديد',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              _label('اسم الصنف'),
              _field(_nameCtrl, 'ادخل اسم الصنف'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _label('سعر الشراء'),
                        _field(_buyCtrl, 'ريال يمني', isNumber: true),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      children: [
                        _label('سعر البيع'),
                        _field(_sellCtrl, 'ريال يمني', isNumber: true),
                      ],
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'بدون سعر الشراء سيظهر سعر البيع كاملاً كربح',
                  style: TextStyle(
                    color: Colors.amber,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _label('الكمية المتوفرة لديك'),
              _field(_qtyCtrl, 'تدخل المخزن كرصيد افتتاحي', isNumber: true),
              TextButton(
                onPressed: () => setState(() => _showMore = !_showMore),
                child: Text(
                  _showMore ? 'إخفاء خيارات أكثر ▲' : 'خيارات أكثر ▼',
                  style: const TextStyle(
                    color: Colors.white,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              if (_showMore) ...[
                _label('سعر البيع - جملة'),
                _field(_sell2Ctrl, 'ادخل سعر البيع الثاني', isNumber: true),
                const SizedBox(height: 8),
                _label('سعر البيع - حد أدنى'),
                _field(_sell3Ctrl, 'ادخل سعر البيع الثالث', isNumber: true),
                const SizedBox(height: 8),
                _label('ملاحظات'),
                _field(_notesCtrl, 'ملاحظات ان وجدت'),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text(
                    'صنف خدمي (بدون مخزون)',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: _isService,
                  activeThumbColor: Colors.cyanAccent,
                  onChanged: (v) => setState(() => _isService = v),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text(
                        'رجوع',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.cyan,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        _saving ? 'جاري...' : 'إضافة',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Align(
        alignment: Alignment.centerRight,
        child: Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    bool isNumber = false,
  }) =>
      TextField(
        controller: c,
      inputFormatters: [if (isNumber) ThousandsFormatter()],
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black87),
        keyboardType: isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.black38),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.92),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      );
}

// ============ 2) اختيار عميل / مورد / موظف + إضافة جديد ============
Future<Map<String, Object?>?> showPartyPickerSheet(
  BuildContext context, {
  required String accountType, // customer | supplier | employee
}) async {
  return showModalBottomSheet<Map<String, Object?>?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PartyPickerSheet(accountType: accountType),
  );
}

class _PartyPickerSheet extends StatefulWidget {
  final String accountType;
  const _PartyPickerSheet({required this.accountType});

  @override
  State<_PartyPickerSheet> createState() => _PartyPickerSheetState();
}

class _PartyPickerSheetState extends State<_PartyPickerSheet> {
  final _searchCtrl = TextEditingController();
  final _partiesRepo = PartiesRepository();
  List<PartyRecord> _all = [];
  bool _loading = true;

  String get _label => widget.accountType == 'supplier'
      ? 'مورد'
      : widget.accountType == 'employee'
          ? 'موظف'
          : 'عميل';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = switch (widget.accountType) {
      'supplier' => await _partiesRepo.getSuppliers(),
      'employee' => await _partiesRepo.getEmployees(),
      _ => await _partiesRepo.getCustomers(),
    };
    if (mounted) {
      setState(() {
        _all = list;
        _loading = false;
      });
    }
  }

  List<PartyRecord> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((r) => r.name.toLowerCase().contains(q)).toList();
  }

  Future<void> _addNew() async {
    final created = await showModalBottomSheet<Map<String, Object?>?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuickAddPartySheet(
        accountType: widget.accountType,
        initialName: _searchCtrl.text.trim(),
      ),
    );
    if (created != null && mounted) {
      await _load();
      if (mounted) Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.7,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 12,
          left: 14,
          right: 14,
          top: 14,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF17393E), Color(0xFF0F2A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            Text(
              'اضافة $_label للفاتورة',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black87),
              decoration: InputDecoration(
                hintText: 'ابحث باسم $_label',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _addNew,
              child: Text(
                _searchCtrl.text.trim().isEmpty
                    ? 'لم تجد $_label؟ أضفه الآن'
                    : 'لم تجد $_label؟ أضف "${_searchCtrl.text.trim()}" الآن',
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : _filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد نتائج',
                            style: TextStyle(color: Colors.white70),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) {
                            final p = _filtered[i];
                            return Card(
                              child: ListTile(
                                title: Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle:
                                    p.phone != null ? Text(p.phone!) : null,
                                onTap: () => Navigator.of(context)
                                    .pop({'id': p.id, 'name': p.name}),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddPartySheet extends StatefulWidget {
  final String accountType;
  final String initialName;
  const _QuickAddPartySheet({
    required this.accountType,
    this.initialName = '',
  });

  @override
  State<_QuickAddPartySheet> createState() => _QuickAddPartySheetState();
}

class _QuickAddPartySheetState extends State<_QuickAddPartySheet> {
  late final _nameCtrl = TextEditingController(text: widget.initialName);
  final _phoneCtrl = TextEditingController();
  bool _saving = false;

  String get _label => widget.accountType == 'supplier'
      ? 'مورد'
      : widget.accountType == 'employee'
          ? 'موظف'
          : 'عميل';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ادخل الاسم')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = PartiesRepository();
      final phone =
          _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim();
      final id = switch (widget.accountType) {
        'supplier' =>
          await repo.addSupplier(name: _nameCtrl.text.trim(), phone: phone),
        'employee' =>
          await repo.addEmployee(name: _nameCtrl.text.trim(), phone: phone),
        _ => await repo.addCustomer(name: _nameCtrl.text.trim(), phone: phone),
      };
      if (!mounted) return;
      Navigator.of(context).pop({'id': id, 'name': _nameCtrl.text.trim()});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          left: 16,
          right: 16,
          top: 16,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF17393E), Color(0xFF0F2A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تسجيل $_label جديد',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _pLabel('الاسم بالكامل'),
              _pField(_nameCtrl, 'اسم $_label'),
              const SizedBox(height: 8),
              _pLabel('رقم الهاتف'),
              _pField(_phoneCtrl, '', isPhone: true),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _saving ? 'جاري...' : 'حفظ بيانات $_label',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pLabel(String t) => Align(
        alignment: Alignment.centerRight,
        child: Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      );

  Widget _pField(
    TextEditingController c,
    String hint, {
    bool isPhone = false,
  }) =>
      TextField(
        controller: c,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black87),
        keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.92),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      );
}

// ============ 3) قائمة الأصناف - شبكة + بحث + فلتر تصنيف ============
Future<({Product product, int qtyMilli})?> showProductPickerSheet(
  BuildContext context, {
  bool isPurchase = false,
}) async {
  return showModalBottomSheet<({Product product, int qtyMilli})?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ProductPickerSheet(isPurchase: isPurchase),
  );
}

class _ProductPickerSheet extends StatefulWidget {
  final bool isPurchase;
  const _ProductPickerSheet({this.isPurchase = false});

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final _searchCtrl = TextEditingController();
  final Map<int, int> _qtyMilli = {};
  List<Product> _products = [];
  List<ProductGroup> _groups = [];
  int? _selectedGroupId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final products = await ProductsRepository().getAll(includeInactive: false);
    final groups = await ProductGroupsRepository().getAll();
    if (mounted) {
      setState(() {
        _products = products;
        _groups = groups;
        _loading = false;
      });
    }
  }

  List<Product> get _filtered {
    var list = _products;
    if (_selectedGroupId != null) {
      list = list.where((p) => p.groupId == _selectedGroupId).toList();
    }
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((p) => p.name.toLowerCase().contains(q)).toList();
    }
    return list;
  }

  int _qtyOf(Product p) {
    final id = p.id;
    if (id == null) return 1000;
    return _qtyMilli[id] ?? 1000;
  }

  void _changeQty(Product p, int delta) {
    final id = p.id;
    if (id == null) return;
    setState(() {
      _qtyMilli[id] = (_qtyOf(p) + delta).clamp(1000, 1000000000);
    });
  }

  String _fmtMinor(int v) => amountText((v / 100), 2);
  String _fmtMilli(int v) {
    final q = v / 1000;
    return q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.85,
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.inventory, color: Colors.blue),
                const SizedBox(width: 6),
                const Text(
                  'اختر الصنف',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'ابحث باسم الصنف...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: const Text('الكل'),
                      selected: _selectedGroupId == null,
                      onSelected: (_) => setState(() => _selectedGroupId = null),
                    ),
                  ),
                  ..._groups.map(
                    (g) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(g.name),
                        selected: _selectedGroupId == g.id,
                        onSelected: (_) =>
                            setState(() => _selectedGroupId = g.id),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? const Center(child: Text('لا توجد أصناف مطابقة'))
                      : GridView.builder(
                          itemCount: items.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.05,
                          ),
                          itemBuilder: (_, i) {
                            final p = items[i];
                            final id = p.id;
                            final qtyMilli = _qtyOf(p);
                            final priceMinor = widget.isPurchase
                                ? p.avgCostMinor
                                : p.sellPriceMinor;
                            return InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => Navigator.of(context).pop(
                                (product: p, qtyMilli: qtyMilli),
                              ),
                              child: Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        p.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        '${_fmtMinor(priceMinor)} ر.ي',
                                        style: const TextStyle(color: Colors.grey),
                                      ),
                                      if (id != null)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            IconButton(
                                              constraints:
                                                  const BoxConstraints(),
                                              padding: EdgeInsets.zero,
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                                size: 20,
                                              ),
                                              onPressed: () =>
                                                  _changeQty(p, -1000),
                                            ),
                                            Text(
                                              _fmtMilli(qtyMilli),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            IconButton(
                                              constraints:
                                                  const BoxConstraints(),
                                              padding: EdgeInsets.zero,
                                              icon: const Icon(
                                                Icons.add_circle_outline,
                                                size: 20,
                                              ),
                                              onPressed: () =>
                                                  _changeQty(p, 1000),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
