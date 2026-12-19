import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  List<Map<String, dynamic>> _suppliers = [];

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  Future<void> _loadSuppliers() async {
    final list = await LocalDB.getSuppliers();
    if (mounted) setState(() => _suppliers = list);
  }

  void _showAddSupplierDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final openingCtrl = TextEditingController(text: '0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('إضافة مورد جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'الاسم الكامل'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'رقم الهاتف'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: addressCtrl,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'العنوان'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: openingCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'الرصيد الافتتاحي'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await LocalDB.addSupplier({
                'name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'address': addressCtrl.text.trim(),
                'openingBalance': double.tryParse(openingCtrl.text) ?? 0,
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              await _loadSuppliers();
            },
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showSuppliersSheet({bool onlyWithBalance = false, bool allowDelete = false}) {
    final list = onlyWithBalance
        ? _suppliers.where((s) => ((s['balance'] ?? 0) as num).toDouble() != 0).toList()
        : _suppliers;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (ctx) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا يوجد موردون لعرضهم')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final s = list[i];
            final bal = ((s['balance'] ?? 0) as num).toDouble();
            return Card(
              child: ListTile(
                title: Text(s['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('هاتف: ${s['phone'] ?? '-'}  |  الرصيد: ${bal.toStringAsFixed(0)} ر.ي'),
                trailing: allowDelete
                    ? IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () async {
                          await LocalDB.deleteSupplier(s['id'].toString());
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          await _loadSuppliers();
                        },
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      ('إضافة مورد جديد', Icons.person_add_alt_1, _showAddSupplierDialog),
      ('المبالغ المتبقية للموردين', Icons.account_balance, () => _showSuppliersSheet(onlyWithBalance: true)),
      ('عرض الموردين الحاليين (${_suppliers.length})', Icons.local_shipping, () => _showSuppliersSheet()),
      ('حذف مورد حالي', Icons.delete_forever, () => _showSuppliersSheet(allowDelete: true)),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الموردين')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: actions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => ListTile(
          tileColor: AppTheme.accentBlue,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          leading: Icon(actions[i].$2, color: Colors.white),
          title: Text(actions[i].$1, style: const TextStyle(fontWeight: FontWeight.bold)),
          onTap: actions[i].$3,
        ),
      ),
    );
  }
}
