import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../repositories/parties_repository.dart';
import '../repositories/reports_repository.dart';
import '../theme/app_theme.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _partiesRepo = PartiesRepository();
  final _reportsRepo = ReportsRepository();
  List<Map<String, dynamic>> _suppliers = [];

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  Future<void> _loadSuppliers() async {
    final parties = await _partiesRepo.getSuppliers();
    final balances = await _reportsRepo.getPartyBalances(isCustomer: false);
    final balanceMap = <int, int>{
      for (final row in balances)
        if (row['id'] is int) row['id'] as int: (row['balance_minor'] as int?) ?? 0,
    };

    final merged = parties
        .map(
          (s) => <String, dynamic>{
            'id': s.id,
            'name': s.name,
            'phone': s.phone ?? '',
            'balance_minor': balanceMap[s.id] ?? 0,
          },
        )
        .toList();

    if (mounted) setState(() => _suppliers = merged);
  }

  Future<bool> _hasSupplierTransactions(Database db, int id) async {
    final purchaseCount = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COUNT(*) FROM purchases
            WHERE supplier_id = ? OR (party_type = 'supplier' AND party_id = ?)
            ''',
            [id, id],
          ),
        ) ??
        0;
    if (purchaseCount > 0) return true;

    final salesRefCount = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COUNT(*) FROM sales
            WHERE party_type = 'supplier' AND party_id = ?
            ''',
            [id],
          ),
        ) ??
        0;
    return salesRefCount > 0;
  }

  Future<void> _deleteSupplierSafely(BuildContext ctx, Map<String, dynamic> s) async {
    final id = s['id'] as int?;
    final balMinor = (s['balance_minor'] ?? 0) as int;
    if (id == null) return;

    final db = await AppDatabase.instance.database;
    final hasTx = await _hasSupplierTransactions(db, id);

    if (balMinor != 0 || hasTx) {
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      if (!mounted) return;
      final balText = (balMinor / 100).toStringAsFixed(2);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'لا يمكن حذف المورد لوجود تعاملات سابقة أو رصيد متبقٍ ($balText ر.ي). يمكنك تعطيله فقط بعد تصفية الحساب.',
          ),
        ),
      );
      return;
    }

    try {
      await db.delete('suppliers', where: 'id = ?', whereArgs: [id]);
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      await _loadSuppliers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف المورد بنجاح.')),
      );
    } on DatabaseException {
      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حذف المورد لارتباطه بسجلات محاسبية.')),
      );
    }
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
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              await _partiesRepo.addSupplier(
                name: name,
                phone: phoneCtrl.text.trim(),
              );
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
        ? _suppliers.where((s) => ((s['balance_minor'] ?? 0) as int) != 0).toList()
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
            final balMinor = (s['balance_minor'] ?? 0) as int;
            final bal = balMinor / 100.0;
            return Card(
              child: ListTile(
                title: Text((s['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('هاتف: ${(s['phone'] ?? '').toString().isEmpty ? '-' : s['phone']}  |  الرصيد: ${bal.toStringAsFixed(2)} ر.ي'),
                trailing: allowDelete
                    ? IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () => _deleteSupplierSafely(ctx, s),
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
