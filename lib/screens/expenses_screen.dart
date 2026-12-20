import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../repositories/cashbox_repository.dart';
import '../theme/app_theme.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final _repo = CashboxRepository();

  bool _loading = true;
  List<Map<String, dynamic>> _expenses = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('expenses', orderBy: 'id DESC', limit: 100);
      if (!mounted) return;
      setState(() => _expenses = rows);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtMinor(int minor) => (minor / 100).toStringAsFixed(2);

  Future<void> _openAddExpenseDialog() async {
    final categoryCtrl = TextEditingController(text: 'تشغيلي');
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('إضافة مصروف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: categoryCtrl,
              decoration: const InputDecoration(labelText: 'التصنيف'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'عنوان المصروف'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              final category = categoryCtrl.text.trim();
              final title = titleCtrl.text.trim();
              final raw = double.tryParse(amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
              final amountMinor = (raw * 100).round();

              if (category.isEmpty || title.isEmpty || amountMinor <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('يرجى تعبئة جميع الحقول بمبلغ صحيح.')),
                );
                return;
              }

              await _repo.recordExpense(
                category: category,
                title: title,
                amountMinor: amountMinor,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    categoryCtrl.dispose();
    titleCtrl.dispose();
    amountCtrl.dispose();

    if (saved == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المصروفات')),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddExpenseDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _expenses.isEmpty
              ? const Center(child: Text('لا توجد مصروفات مسجلة'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: _expenses.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final e = _expenses[i];
                      final amountMinor = (e['amount_minor'] as int?) ?? 0;
                      return ListTile(
                        title: Text((e['title'] as String?) ?? ''),
                        subtitle: Text('${e['category'] ?? ''} • ${e['created_at'] ?? ''}'),
                        trailing: Text(_fmtMinor(amountMinor)),
                      );
                    },
                  ),
                ),
    );
  }
}
