import 'package:flutter/material.dart';
import '../repositories/reports_repository.dart';

class CompanyActivityScreen extends StatefulWidget {
  const CompanyActivityScreen({super.key});

  @override
  State<CompanyActivityScreen> createState() => _CompanyActivityScreenState();
}

class _CompanyActivityScreenState extends State<CompanyActivityScreen> {
  final _repo = ReportsRepository();
  CompanySummaryReport? _summary;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await _repo.getCompanySummary();
    if (!mounted) return;
    setState(() {
      _summary = s;
      _loading = false;
    });
  }

  String _money(int minor) => (minor / 100.0).toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final netProfit = s == null ? 0 : (s.totalSales - s.totalPurchases - s.totalExpenses);
    return Scaffold(
      appBar: AppBar(title: const Text('نشاط الشركة')),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _row('إجمالي المبيعات', _money(s.totalSales)),
                _row('إجمالي المشتريات', _money(s.totalPurchases)),
                _row('إجمالي المصروفات', _money(s.totalExpenses)),
                _row('رصيد الصندوق', _money(s.cashBalance)),
                _row('ذمم العملاء (مدين)', _money(s.totalReceivable)),
                _row('ذمم الموردين (دائن)', _money(s.totalPayable)),
                _row('صافي الربح التقديري', _money(netProfit)),
              ],
            ),
    );
  }

  Widget _row(String label, String value) {
    return Card(
      child: ListTile(
        title: Text(label),
        trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }
}
