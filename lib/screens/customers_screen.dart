import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../repositories/parties_repository.dart';
import '../repositories/reports_repository.dart';
import '../theme/app_theme.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _partiesRepo = PartiesRepository();
  final _reportsRepo = ReportsRepository();
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    final parties = await _partiesRepo.getCustomers();
    final balances = await _reportsRepo.getPartyBalances(isCustomer: true);
    final balanceMap = <int, int>{
      for (final row in balances)
        if (row['id'] is int) row['id'] as int: (row['balance_minor'] as int?) ?? 0,
    };

    final merged = parties
        .map(
          (p) => <String, dynamic>{
            'id': p.id,
            'name': p.name,
            'phone': p.phone ?? '',
            'balance_minor': balanceMap[p.id] ?? 0,
          },
        )
        .toList();

    if (mounted) setState(() => _customers = merged);
  }

  Future<bool> _hasCustomerTransactions(Database db, int id) async {
    final salesCount = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COUNT(*) FROM sales
            WHERE customer_id = ? OR (party_type = 'customer' AND party_id = ?)
            ''',
            [id, id],
          ),
        ) ??
        0;
    if (salesCount > 0) return true;

    final purchasesRefCount = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COUNT(*) FROM purchases
            WHERE party_type = 'customer' AND party_id = ?
            ''',
            [id],
          ),
        ) ??
        0;
    return purchasesRefCount > 0;
  }

  Future<void> _deleteCustomerSafely(BuildContext ctx, Map<String, dynamic> c) async {
    final id = c['id'] as int?;
    final balMinor = (c['balance_minor'] ?? 0) as int;
    if (id == null) return;

    final db = await AppDatabase.instance.database;
    final hasTx = await _hasCustomerTransactions(db, id);

    if (balMinor != 0 || hasTx) {
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      if (!mounted) return;
      final balText = (balMinor / 100).toStringAsFixed(2);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'لا يمكن حذف العميل لوجود تعاملات سابقة أو رصيد متبقٍ ($balText ر.ي). يمكنك تعطيله فقط بعد تصفية الحساب.',
          ),
        ),
      );
      return;
    }

    try {
      await db.delete('customers', where: 'id = ?', whereArgs: [id]);
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      await _loadCustomers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف العميل بنجاح.')),
      );
    } on DatabaseException {
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حذف العميل لارتباطه بسجلات محاسبية.')),
      );
    }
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
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              await _partiesRepo.addCustomer(
                name: name,
                phone: phoneCtrl.text.trim(),
              );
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
        ? _customers.where((c) => ((c['balance_minor'] ?? 0) as int) != 0).toList()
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
            final balMinor = (c['balance_minor'] ?? 0) as int;
            final bal = balMinor / 100.0;
            return Card(
              child: ListTile(
                title: Text((c['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('هاتف: ${(c['phone'] ?? '').toString().isEmpty ? '-' : c['phone']}  |  الرصيد: ${bal.toStringAsFixed(2)} ر.ي'),
                trailing: allowDelete
                    ? IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () => _deleteCustomerSafely(ctx, c),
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
