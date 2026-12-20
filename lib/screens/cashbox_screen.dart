import 'package:flutter/material.dart';
import '../models/cash_expense.dart';
import '../repositories/cashbox_repository.dart';
import '../theme/app_theme.dart';

class CashboxScreen extends StatefulWidget {
  const CashboxScreen({super.key});

  @override
  State<CashboxScreen> createState() => _CashboxScreenState();
}

class _CashboxScreenState extends State<CashboxScreen> {
  final _repo = CashboxRepository();

  int _balanceMinor = 0;
  bool _loading = true;
  List<CashTransactionRecord> _transactions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final balance = await _repo.getBalanceMinor();
      final txs = await _repo.getRecentTransactions(limit: 100);
      if (!mounted) return;
      setState(() {
        _balanceMinor = balance;
        _transactions = txs;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtMinor(int minor) => (minor / 100).toStringAsFixed(2);

  Future<void> _openManualDialog(CashDirection direction) async {
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final isIn = direction == CashDirection.inFlow;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(isIn ? 'إيداع في الصندوق' : 'سحب من الصندوق'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'البيان / الوصف'),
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
              final raw = double.tryParse(amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
              final amountMinor = (raw * 100).round();
              final desc = descCtrl.text.trim();

              if (amountMinor <= 0 || desc.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('أدخل مبلغاً صحيحاً وبياناً للحركة.')),
                );
                return;
              }

              if (!isIn && amountMinor > _balanceMinor) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('رصيد الصندوق غير كافٍ للسحب.')),
                );
                return;
              }

              await _repo.recordManualCash(
                direction: direction,
                amountMinor: amountMinor,
                description: desc,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    amountCtrl.dispose();
    descCtrl.dispose();

    if (saved == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الصندوق')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الرصيد الحالي'),
                const SizedBox(height: 6),
                Text(
                  _fmtMinor(_balanceMinor),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _openManualDialog(CashDirection.inFlow),
                        icon: const Icon(Icons.add),
                        label: const Text('إيداع'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openManualDialog(CashDirection.outFlow),
                        icon: const Icon(Icons.remove),
                        label: const Text('سحب'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _transactions.isEmpty
                    ? const Center(child: Text('لا توجد حركات مسجلة'))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _transactions.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final tx = _transactions[i];
                            final isIn = tx.direction == CashDirection.inFlow;
                            return ListTile(
                              leading: Icon(
                                isIn ? Icons.south_west : Icons.north_east,
                                color: isIn ? Colors.green : Colors.redAccent,
                              ),
                              title: Text(tx.description ?? 'حركة صندوق #${tx.id}'),
                              subtitle: Text(tx.createdAt),
                              trailing: Text(
                                '${isIn ? '+' : '-'}${_fmtMinor(tx.amountMinor)}',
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
