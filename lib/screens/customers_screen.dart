import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    final list = await LocalDB.getCustomers();
    if (mounted) setState(() => _customers = list);
  }

  void _showAddCustomerDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final openingCtrl = TextEditingController(text: '0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('إضافة عميل جديد'),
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
              await LocalDB.addCustomer({
                'name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'address': addressCtrl.text.trim(),
                'openingBalance': double.tryParse(openingCtrl.text) ?? 0,
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              await _loadCustomers();
            },
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showCustomersSheet({bool onlyWithBalance = false, bool allowDelete = false}) {
    final list = onlyWithBalance
        ? _customers.where((c) => ((c['balance'] ?? 0) as num).toDouble() != 0).toList()
        : _customers;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      builder: (ctx) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('لا يوجد عملاء لعرضهم')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final c = list[i];
            final bal = ((c['balance'] ?? 0) as num).toDouble();
            return Card(
              child: ListTile(
                title: Text(c['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('هاتف: ${c['phone'] ?? '-'}  |  الرصيد: ${bal.toStringAsFixed(0)} ر.ي'),
                trailing: allowDelete
                    ? IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () async {
                          await LocalDB.deleteCustomer(c['id'].toString());
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          await _loadCustomers();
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
      ('إضافة عميل جديد', Icons.person_add, _showAddCustomerDialog),
      ('المبالغ المتبقية عند العملاء', Icons.account_balance_wallet, () => _showCustomersSheet(onlyWithBalance: true)),
      ('عرض العملاء الحاليين (${_customers.length})', Icons.people, () => _showCustomersSheet()),
      ('حذف عميل حالي', Icons.person_remove, () => _showCustomersSheet(allowDelete: true)),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('إدارة العملاء')),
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
