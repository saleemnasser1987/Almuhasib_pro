import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class CashboxScreen extends StatefulWidget {
  const CashboxScreen({super.key});

  @override
  State<CashboxScreen> createState() => _CashboxScreenState();
}

class _CashboxScreenState extends State<CashboxScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  double _balance = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await LocalDB.getCashBalance();
    if (mounted) setState(() => _balance = b);
  }

  Future<void> _submit(String type) async {
    final amt = double.tryParse(_amount.text) ?? 0;
    if (amt <= 0) return;

    await LocalDB.addCashTransaction({
      'title': _title.text.trim().isEmpty ? (type == 'in' ? 'إيداع' : 'سحب') : _title.text.trim(),
      'amount': amt,
      'type': type,
    });
    _title.clear();
    _amount.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الصندوق')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'الرصيد الحالي: ${_balance.toStringAsFixed(0)} ر.ي',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(controller: _title, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'البيان (مثال: فاتورة كهرباء)')),
          const SizedBox(height: 10),
          TextField(controller: _amount, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.black87), decoration: const InputDecoration(hintText: 'المبلغ بالريال اليمني')),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
                  onPressed: () => _submit('in'),
                  child: const Text('إضافة إلى الصندوق', style: TextStyle(color: Colors.white)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                  onPressed: () => _submit('out'),
                  child: const Text('خصم من الصندوق', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
