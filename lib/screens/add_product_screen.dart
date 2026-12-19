import 'package:flutter/material.dart';
import '../services/local_db.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _barcode = TextEditingController();
  final _name = TextEditingController();
  final _notes = TextEditingController();
  final _buyPrice = TextEditingController();
  final _retailPrice = TextEditingController();
  final _wholesalePrice = TextEditingController();
  final _minPrice = TextEditingController();
  final _qty = TextEditingController();

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال اسم الصنف')),
      );
      return;
    }

    await LocalDB.addProduct({
      'barcode': _barcode.text.trim(),
      'name': _name.text.trim(),
      'notes': _notes.text.trim(),
      'buyPrice': double.tryParse(_buyPrice.text) ?? 0,
      'price': double.tryParse(_retailPrice.text) ?? 0,
      'wholesalePrice': double.tryParse(_wholesalePrice.text) ?? 0,
      'minPrice': double.tryParse(_minPrice.text) ?? 0,
      'qty': double.tryParse(_qty.text) ?? 0,
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ الصنف بنجاح')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة صنف جديد')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _barcode, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'الباركود (مثال: 10001)')),
          const SizedBox(height: 10),
          TextField(controller: _name, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'اسم الصنف بالكامل')),
          const SizedBox(height: 10),
          TextField(controller: _notes, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'ملاحظات إضافية')),
          const SizedBox(height: 10),
          TextField(controller: _buyPrice, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'سعر الشراء')),
          const SizedBox(height: 10),
          TextField(controller: _retailPrice, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'سعر البيع - تجزئة')),
          const SizedBox(height: 10),
          TextField(controller: _wholesalePrice, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'سعر البيع - جملة')),
          const SizedBox(height: 10),
          TextField(controller: _minPrice, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'سعر البيع - حد أدنى')),
          const SizedBox(height: 10),
          TextField(controller: _qty, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'الكمية المتوفرة في المخزن')),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _save,
            child: const Text('حفظ البيانات', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
