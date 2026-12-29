import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';
import '../utils/amounts.dart';
import '../utils/formatters.dart';

/// ترحيل النقدية من صندوق اليومية إلى الصندوق الرئيسي.
class CashTransferScreen extends StatefulWidget {
  const CashTransferScreen({super.key});
  @override
  State<CashTransferScreen> createState() => _CashTransferScreenState();
}

class _CashTransferScreenState extends State<CashTransferScreen> {
  int daily = 0, main = 0;
  bool saving = false;
  final amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<int> _balance(dynamic db, int account) async {
    final rows = await db.rawQuery(
        'SELECT COALESCE(SUM(debit_minor-credit_minor),0) v FROM journal_lines WHERE account_id=?',
        [account]);
    return (rows.first['v'] as num).toInt();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final ids = await db.transaction(ChartOfAccounts.ensureDefaults);
    final d = await _balance(db, ids[ChartOfAccounts.cashCode]!);
    final m = await _balance(db, ids[ChartOfAccounts.mainCashCode]!);
    if (mounted) {
      setState(() {
        daily = d;
        main = m;
      });
    }
  }

  Future<void> _transfer(int value) async {
    if (saving) return;
    final ok = value > 0 &&
        value <= daily &&
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الترحيل'),
                content: Text(
                    'ترحيل ${AppFormatters.formatMoneyMinor(value)} إلى الصندوق الرئيسي؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true), child: const Text('ترحيل')),
                ],
              ),
            ) ==
            true;
    if (!ok) return;
    saving = true;
    try {
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final ids = await ChartOfAccounts.ensureDefaults(txn);
        final entry = await txn.insert('journal_entries', {
          'reference': 'TRF-${DateTime.now().microsecondsSinceEpoch}',
          'description': 'ترحيل من صندوق اليومية إلى الصندوق الرئيسي',
        });
        for (final (code, debit, credit) in [
          (ChartOfAccounts.mainCashCode, value, 0),
          (ChartOfAccounts.cashCode, 0, value),
        ]) {
          await txn.insert('journal_lines', {
            'entry_id': entry,
            'account_id': ids[code]!,
            'debit_minor': debit,
            'credit_minor': credit,
          });
        }
      });
      amount.clear();
      await _load();
    } finally {
      saving = false;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('إغلاق اليومية')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            ListTile(
                title: const Text('صندوق اليومية'),
                trailing: Text(AppFormatters.formatMoneyMinor(daily))),
            ListTile(
                title: const Text('الصندوق الرئيسي'),
                trailing: Text(AppFormatters.formatMoneyMinor(main))),
            FilledButton(
                onPressed: daily > 0 ? () => _transfer(daily) : null,
                child: const Text('إغلاق اليومية وترحيل كامل الرصيد')),
            const SizedBox(height: 24),
            TextField(
              controller: amount,
              inputFormatters: [ThousandsFormatter()],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'أو رحّل مبلغاً محدداً'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                var value = 0;
                try {
                  value = AppFormatters.parseMoneyToMinor(amount.text);
                } catch (_) {}
                _transfer(value);
              },
              child: const Text('ترحيل المبلغ'),
            ),
          ]),
        ),
      );
}
