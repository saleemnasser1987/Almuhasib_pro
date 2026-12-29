import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import '../models/product.dart';
import '../repositories/products_repository.dart';
import 'add_product_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _repo = ProductsRepository();
  final _searchCtrl = TextEditingController();

  bool _includeInactive = false;
  bool _loading = true;
  List<Product> _items = const [];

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
    setState(() => _loading = true);
    try {
      final rows = await _repo.getAll(
        includeInactive: _includeInactive,
        search: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() => _items = rows);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddProduct() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddProductScreen()),
    );
    if (added == true) {
      await _load();
    }
  }

  Future<void> _toggleActive(Product product) async {
    if (product.id == null) return;
    await _repo.setActive(product.id!, !product.isActive);
    await _load();
  }

  String _formatMinor(int minor) => amountText((minor / 100), 2);
  String _formatMilli(int milli) {
    final qty = milli / 1000;
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(3);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المخزون'),
        actions: [
          IconButton(
            tooltip: 'إظهار المعطلة',
            tooltip: 'إظهار الأصناف الموقوفة',
            icon: Icon(_includeInactive ? Icons.visibility : Icons.visibility_off),
            onPressed: () {
              setState(() => _includeInactive = !_includeInactive);
              _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddProduct,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'بحث بالاسم أو SKU أو الباركود',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          _load();
                        },
                      ),
              ),
              onChanged: (_) => _load(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? const Center(child: Text('لا توجد أصناف مطابقة'))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final p = _items[i];
                            return ListTile(
                              title: Text(p.name),
                              subtitle: Text(
                                'رصيد: ${_formatMilli(p.stockMilli)} | بيع: ${_formatMinor(p.sellPriceMinor)} | شراء: ${_formatMinor(p.avgCostMinor)}',
                              ),
                              trailing: PopupMenuButton<void>(
                                itemBuilder: (_) => [
                                  PopupMenuItem<void>(
                                    onTap: () => _toggleActive(p),
                                    child: Text(p.isActive ? 'إيقاف الصنف' : 'إعادة تفعيله'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
