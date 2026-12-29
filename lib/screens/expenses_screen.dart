import '../widgets/money_account_picker.dart';
import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../repositories/cashbox_repository.dart';
import '../repositories/settings_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final _repo = CashboxRepository();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _expenses = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('expenses', orderBy: 'id DESC', limit: 100);
      if (!mounted) return;
      setState(() => _expenses = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddExpenseDialog() async {
    final categoryCtrl = TextEditingController(text: 'تشغيلي');
    final titleCtrl = TextEditingController();
    int? accountId;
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
            MoneyAccountPicker(onChanged: (id, _) => accountId = id),
            TextField(
              controller: amountCtrl, inputFormatters: [ThousandsFormatter()],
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
              final int amountMinor;
              try {
                amountMinor = AppFormatters.parseMoneyToMinor(amountCtrl.text);
              } on FormatException {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('يرجى تعبئة جميع الحقول بمبلغ صحيح.')),
                );
                return;
              }

              if (category.isEmpty || title.isEmpty || amountMinor <= 0) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('يرجى تعبئة جميع الحقول بمبلغ صحيح.')),
                );
                return;
              }

              try {
                await _repo.recordExpense(
          accountId: accountId,
                  category: category,
                  title: title,
                  amountMinor: amountMinor,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('تعذر تسجيل المصروف: $e')),
                );
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      categoryCtrl.dispose();
      titleCtrl.dispose();
      amountCtrl.dispose();
    });

    if (saved == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = SettingsRepository.instance.notifier.value.currencySymbol;
    return Scaffold(
      appBar: AppBar(title: const Text('المصروفات')),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddExpenseDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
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
                            trailing: Text(
                              AppFormatters.formatMoneyMinor(amountMinor, symbol: symbol),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
