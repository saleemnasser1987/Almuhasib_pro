import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';
import 'add_product_screen.dart';

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key});

  void _showProductsList(BuildContext context, {bool lowStockOnly = false}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (_) => FutureBuilder<List<Map<String, dynamic>>>(
        future: LocalDB.getProducts(),
        builder: (ctx, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          var list = snap.data!;
          if (lowStockOnly) {
            list = list.where((p) => ((p['qty'] ?? 0) as num).toDouble() <= 5).toList();
          }
          if (list.isEmpty) {
            return const Center(child: Text('لا توجد أصناف للعرض'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final p = list[i];
              return Card(
                child: ListTile(
                  title: Text(p['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('الباركود: ${p['barcode'] ?? '-'}  |  سعر البيع: ${p['price'] ?? 0} ر.ي'),
                  trailing: Text(
                    'الكمية: ${p['qty'] ?? 0}',
                    style: const TextStyle(color: AppTheme.accentLight, fontWeight: FontWeight.bold),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showStockMovements(BuildContext context) async {
    final sales = await LocalDB.getSales();
    final purchases = await LocalDB.getPurchases();
    if (!context.mounted) return;

    final movements = [
      ...sales.map((e) => ('صرف (مبيعات #${e['id'] ?? '-'})', (e['date'] ?? '').toString(), Colors.orangeAccent)),
      ...purchases.map((e) => ('إضافة (مشتريات #${e['id'] ?? '-'})', (e['date'] ?? '').toString(), Colors.lightGreenAccent)),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (_) => movements.isEmpty
          ? const Center(child: Text('لا توجد عمليات مخزنية مسجلة'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: movements.length,
              itemBuilder: (_, i) {
                final m = movements[i];
                final dateStr = m.$2.length >= 10 ? m.$2.substring(0, 10) : m.$2;
                return Card(
                  child: ListTile(
                    title: Text(m.$1, style: TextStyle(color: m.$3, fontWeight: FontWeight.bold)),
                    trailing: Text(dateStr, style: const TextStyle(color: Colors.white70)),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _addLookupItemDialog(
    BuildContext context, {
    required String title,
    required String hint,
    required String prefsKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = List<String>.from(prefs.getStringList(prefsKey) ?? []);
    final ctrl = TextEditingController();
    if (!context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              style: const TextStyle(color: Colors.black87),
              decoration: InputDecoration(hintText: hint),
            ),
            if (existing.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('العناصر الحالية: ${existing.join('، ')}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    final val = ctrl.text.trim();
    ctrl.dispose();
    if (ok == true && val.isNotEmpty) {
      if (!existing.contains(val)) {
        existing.insert(0, val);
        await prefs.setStringList(prefsKey, existing);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ "$val" بنجاح')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final buttons = [
      ('إضافة صنف جديد', Icons.add_circle_outline, () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const AddProductScreen()));
      }),
      ('الأصناف المتوفرة في المخزن', Icons.inventory_2_outlined, () {
        _showProductsList(context, lowStockOnly: false);
      }),
      ('أصناف تنفد قريباً', Icons.warning_amber_rounded, () {
        _showProductsList(context, lowStockOnly: true);
      }),
      ('العمليات المخزنية', Icons.swap_horiz, () => _showStockMovements(context)),
      ('إضافة تصنيف جديد', Icons.category_outlined, () {
        _addLookupItemDialog(
          context,
          title: 'إضافة تصنيف جديد',
          hint: 'مثال: إكسسوارات، شاشات',
          prefsKey: 'inventory_categories_v1',
        );
      }),
      ('إضافة وحدة صنف', Icons.straighten, () {
        _addLookupItemDialog(
          context,
          title: 'إضافة وحدة صنف',
          hint: 'مثال: حبة، كرتون، متر',
          prefsKey: 'inventory_units_v1',
        );
      }),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المخزن')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: buttons.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => ListTile(
          tileColor: AppTheme.accentBlue.withValues(alpha: 0.85),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          leading: Icon(buttons[i].$2, color: Colors.white),
          title: Text(buttons[i].$1, style: const TextStyle(fontWeight: FontWeight.bold)),
          onTap: buttons[i].$3,
        ),
      ),
    );
  }
}
