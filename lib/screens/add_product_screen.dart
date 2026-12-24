import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../repositories/products_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repo = ProductsRepository();

  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _buyPriceCtrl = TextEditingController(text: '0');
  final _sellPriceCtrl = TextEditingController(text: '0');
  final _openingStockCtrl = TextEditingController(text: '0');

  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _barcodeCtrl.dispose();
    _buyPriceCtrl.dispose();
    _sellPriceCtrl.dispose();
    _openingStockCtrl.dispose();
    super.dispose();
  }

  String? _validateNonNegativeMoney(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    try {
      final minor = AppFormatters.parseMoneyToMinor(v);
      if (minor < 0) return 'لا يُسمح بالقيم السالبة';
      return null;
    } on FormatException {
      return 'صيغة المبلغ غير صالحة';
    }
  }

  String? _validateNonNegativeQty(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    try {
      final milli = AppFormatters.parseQtyToMilli(v);
      if (milli < 0) return 'لا يُسمح بالقيم السالبة';
      return null;
    } on FormatException {
      return 'صيغة الكمية غير صالحة';
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    final int buyMinor;
    final int sellMinor;
    final int stockMilli;
    try {
      buyMinor = _buyPriceCtrl.text.trim().isEmpty
          ? 0
          : AppFormatters.parseMoneyToMinor(_buyPriceCtrl.text);
      sellMinor = _sellPriceCtrl.text.trim().isEmpty
          ? 0
          : AppFormatters.parseMoneyToMinor(_sellPriceCtrl.text);
      stockMilli = _openingStockCtrl.text.trim().isEmpty
          ? 0
          : AppFormatters.parseQtyToMilli(_openingStockCtrl.text);
    } on FormatException catch (e) {
      _showSnack(e.message);
      return;
    }

    if (buyMinor < 0 || sellMinor < 0 || stockMilli < 0) {
      _showSnack('لا يُسمح بالقيم السالبة للأسعار أو الرصيد الافتتاحي.');
      return;
    }

    setState(() => _saving = true);
    try {
      final product = Product(
        name: _nameCtrl.text.trim(),
        sku: _skuCtrl.text.trim().isEmpty ? null : _skuCtrl.text.trim(),
        barcode: _barcodeCtrl.text.trim().isEmpty ? null : _barcodeCtrl.text.trim(),
        buyPriceMinor: buyMinor,
        sellPriceMinor: sellMinor,
        stockMilli: stockMilli,
        isActive: true,
      );

      await _repo.createWithOpeningStock(product);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DatabaseException catch (e) {
      if (!mounted) return;
      final msg = e.isUniqueConstraintError()
          ? 'رمز SKU أو الباركود مستخدم مسبقاً لصنف آخر.'
          : 'تعذر حفظ الصنف في قاعدة البيانات.';
      _showSnack(msg);
    } catch (_) {
      if (!mounted) return;
      _showSnack('حدث خطأ غير متوقع أثناء الحفظ.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  InputDecoration _fieldDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(
        color: AppTheme.bgDark,
        fontWeight: FontWeight.w700,
      ),
      floatingLabelStyle: const TextStyle(
        color: Colors.cyanAccent,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: const TextStyle(color: Colors.black45),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة صنف')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600),
              decoration: _fieldDecoration('اسم الصنف *', hint: 'مثال: سكر 1 كجم'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _skuCtrl,
              style: const TextStyle(color: Colors.black87),
              decoration: _fieldDecoration('رمز SKU (اختياري)', hint: 'مثال: PRD-001'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _barcodeCtrl,
              style: const TextStyle(color: Colors.black87),
              decoration: _fieldDecoration('الباركود (اختياري)', hint: 'امسح أو أدخل الباركود'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _buyPriceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.black87),
              decoration: _fieldDecoration('سعر الشراء', hint: '0.00'),
              validator: _validateNonNegativeMoney,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _sellPriceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.black87),
              decoration: _fieldDecoration('سعر البيع', hint: '0.00'),
              validator: _validateNonNegativeMoney,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _openingStockCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.black87),
              decoration: _fieldDecoration('الرصيد الافتتاحي', hint: '0'),
              validator: _validateNonNegativeQty,
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accentBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                onPressed: _saving ? null : _submit,
                child: Text(
                  _saving ? 'جاري الحفظ...' : 'حفظ الصنف',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
