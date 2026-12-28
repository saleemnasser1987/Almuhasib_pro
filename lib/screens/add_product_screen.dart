import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import '../models/product.dart';
import '../models/product_group.dart';
import '../repositories/products_repository.dart';
import '../repositories/product_groups_repository.dart';
import 'add_category_screen.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repo = ProductsRepository();
  final _groupsRepo = ProductGroupsRepository();

  final _nameCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _buyPriceCtrl = TextEditingController(text: '0');
  final _sell1Ctrl = TextEditingController(text: '0');
  final _sell2Ctrl = TextEditingController(text: '0');
  final _sell3Ctrl = TextEditingController(text: '0');
  final _stockCtrl = TextEditingController(text: '0');

  List<ProductGroup> _groups = [];
  int? _selectedGroupId;
  bool _isService = false;
  bool _loadingGroups = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _notesCtrl.dispose();
    _buyPriceCtrl.dispose();
    _sell1Ctrl.dispose();
    _sell2Ctrl.dispose();
    _sell3Ctrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadGroups({int? selectId}) async {
    setState(() => _loadingGroups = true);
    try {
      final groups = await _groupsRepo.getAll();
      if (!mounted) return;
      final hasSelected = groups.any((g) => g.id == _selectedGroupId);
      int? nextSelected;
      if (selectId != null && groups.any((g) => g.id == selectId)) {
        nextSelected = selectId;
      } else if (hasSelected) {
        nextSelected = _selectedGroupId;
      } else if (groups.isNotEmpty) {
        nextSelected = groups.first.id;
      }
      setState(() {
        _groups = groups;
        _selectedGroupId = nextSelected;
        _loadingGroups = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingGroups = false);
    }
  }

  Future<void> _openAddCategory() async {
    final newGroupId = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => const AddCategoryScreen()),
    );
    if (newGroupId != null && mounted) {
      await _loadGroups(selectId: newGroupId);
    }
  }

  int _parseMinor(String input) {
    final v = double.tryParse(input.trim().replaceAll(',', '')) ?? 0;
    return (v * 100).round();
  }

  int _parseMilli(String input) {
    final v = double.tryParse(input.trim().replaceAll(',', '')) ?? 0;
    return (v * 1000).round();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    final buyMinor = _parseMinor(_buyPriceCtrl.text);
    final sell1Minor = _parseMinor(_sell1Ctrl.text);
    final sell2Minor = _parseMinor(_sell2Ctrl.text);
    final sell3Minor = _parseMinor(_sell3Ctrl.text);
    final stockMilli = _isService ? 0 : _parseMilli(_stockCtrl.text);

    if (buyMinor < 0 ||
        sell1Minor < 0 ||
        sell2Minor < 0 ||
        sell3Minor < 0 ||
        stockMilli < 0) {
      _showSnack('لا يسمح بالقيم السالبة.');
      return;
    }

    setState(() => _saving = true);
    try {
      final groupId =
          _selectedGroupId ?? await _groupsRepo.ensureDefaultGroup();

      final product = Product(
        groupId: groupId,
        name: _nameCtrl.text.trim(),
        sku: null,
        barcode: null,
        lastCostMinor: buyMinor,
        avgCostMinor: buyMinor,
        sellPriceMinor: sell1Minor,
        sellPrice2Minor: sell2Minor,
        sellPrice3Minor: sell3Minor,
        stockMilli: stockMilli,
        isActive: true,
        isService: _isService,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        imagePath: null,
      );

      await _repo.createWithOpeningStock(product);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _showSnack('خطأ أثناء الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _label(String text) {
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 14),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.black38),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.92),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text(
            'إضافة صنف جديد',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF17393E), Color(0xFF0F2A2E)],
            ),
          ),
          child: SafeArea(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                children: [
                  Column(
                    children: [
                      const Text(
                        'صورة الصنف',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _showSnack(
                            'إضافة صورة ستتوفر بعد ربط image_picker'),
                        child: Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            color: Colors.cyanAccent.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.add_photo_alternate,
                            size: 52,
                            color: Colors.cyanAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _label('اسم الصنف بالكامل'),
                  TextFormField(
                    controller: _nameCtrl,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration('ادخل اسم الصنف'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                  ),
                  Row(
                    children: [
                      Expanded(child: _label('ملاحظات إضافية')),
                      Expanded(child: _label('تعيين كصنف خدمي')),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _notesCtrl,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black87),
                          decoration: _fieldDecoration(
                              'ادخل ملاحظات الصنف ان وجدت'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _isService = !_isService),
                          child: Container(
                            height: 48,
                            decoration: BoxDecoration(
                              color: _isService
                                  ? Colors.cyanAccent
                                  : Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Center(
                              child: Text(
                                _isService ? 'خدمي ✓' : 'تعيين كصنف خدمي',
                                style: const TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _label('التصنيف')),
                      Expanded(child: _label('تصنيف جديد')),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: _loadingGroups
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Center(
                                      child: CircularProgressIndicator()),
                                )
                              : DropdownButtonHideUnderline(
                                  child: DropdownButton<int?>(
                                    dropdownColor: Colors.white,
                                    style: const TextStyle(color: Colors.black87, fontFamily: 'Cairo'),
                                    value: _selectedGroupId,
                                    isExpanded: true,
                                    items: [
                                      const DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text('بدون تصنيف'),
                                      ),
                                      ..._groups.map(
                                        (g) => DropdownMenuItem<int?>(
                                          value: g.id,
                                          child: Text(g.name),
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) => setState(
                                        () => _selectedGroupId = v),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _openAddCategory,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.cyan,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text(
                            'تصنيف جديد',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                  _label('سعر الشراء'),
                  TextFormField(
                    controller: _buyPriceCtrl, inputFormatters: [ThousandsFormatter()],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration('ريال يمني'),
                  ),
                  _label('سعر البيع - تجزئة'),
                  TextFormField(
                    controller: _sell1Ctrl, inputFormatters: [ThousandsFormatter()],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration('ادخل سعر البيع الأول'),
                  ),
                  _label('سعر البيع - جملة'),
                  TextFormField(
                    controller: _sell2Ctrl, inputFormatters: [ThousandsFormatter()],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration('ادخل سعر البيع الثاني'),
                  ),
                  _label('سعر البيع - حد أدنى للسعر'),
                  TextFormField(
                    controller: _sell3Ctrl, inputFormatters: [ThousandsFormatter()],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration('ادخل سعر البيع الثالث'),
                  ),
                  _label('الكمية المتوفرة في المخزن'),
                  TextFormField(
                    controller: _stockCtrl,
                    enabled: !_isService,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87),
                    decoration: _fieldDecoration(_isService
                        ? 'الصنف الخدمي بدون مخزون'
                        : 'ادخل الكمية كرصيد افتتاحي ان وجدت'),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                      child: Text(
                        _saving ? 'جاري الحفظ...' : 'حفظ البيانات',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
