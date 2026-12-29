import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../core/database/chart_of_accounts.dart';

const moneyAccountsWhere = "code LIKE 'BANK-%' OR code LIKE 'CASH-%' OR code LIKE 'WALLET-%' "
    "OR code LIKE 'PETTY%' OR code IN ('1010','1015')";

/// اختيار الصندوق أو البنك. يعيد المعرّف وهل هو بنك.
class MoneyAccountPicker extends StatefulWidget {
  const MoneyAccountPicker({super.key, required this.onChanged});
  final void Function(int id, bool isBank) onChanged;
  @override
  State<MoneyAccountPicker> createState() => _MoneyAccountPickerState();
}

class _MoneyAccountPickerState extends State<MoneyAccountPicker> {
  List<Map<String, Object?>> accounts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    await db.transaction(ChartOfAccounts.ensureDefaults);
    final rows =
        await db.query('accounts', where: moneyAccountsWhere, orderBy: 'code');
    if (mounted) setState(() => accounts = rows);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DropdownButtonFormField<int>(
          isExpanded: true,
          decoration: const InputDecoration(
              labelText: 'الصندوق / البنك (الافتراضي: صندوق اليومية)'),
          items: [
            for (final a in accounts)
              DropdownMenuItem(value: a['id'] as int, child: Text('${a['name']}')),
          ],
          onChanged: (id) {
            if (id == null) return;
            final code = '${accounts.firstWhere((a) => a['id'] == id)['code']}';
            widget.onChanged(id, code.startsWith('BANK-'));
          },
        ),
      );
}
