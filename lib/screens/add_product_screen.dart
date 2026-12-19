import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../repositories/products_repository.dart';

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

  int _parseMinor(String input) {
    final normalized = input.trim().replaceAll(',', '.');
    final value = double.tryParse(normalized) ?? 0;
    return (value * 100).round();
  }

  int _parseMilli(String input) {
    final normalized = input.trim().replaceAll(',', '.');
    final value = double.tryParse(normalized) ?? 0;
    return (value * 1000).round();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    final buyMinor = _parseMinor(_buyPriceCtrl.text);
    final sellMinor = _parseMinor(_sellPriceCtrl.text);
    final stockMilli = _parseMilli(_openingStockCtrl.text);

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
              decoration: const InputDecoration(labelText: 'اسم الصنف *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _skuCtrl,
              decoration: const InputDecoration(labelText: 'رمز SKU (اختياري)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _barcodeCtrl,
              decoration: const InputDecoration(labelText: 'الباركود (اختياري)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _buyPriceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'سعر الشراء'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sellPriceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'سعر البيع'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _openingStockCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'جاري الحفظ...' : 'حفظ الصنف'),
            ),
          ],
        ),
      ),
    );
  }
}
