import 'package:flutter/material.dart';
import '../repositories/reports_repository.dart';
import '../repositories/settings_repository.dart';
import '../utils/formatters.dart';

class CompanyActivityScreen extends StatefulWidget {
  const CompanyActivityScreen({super.key});

  @override
  State<CompanyActivityScreen> createState() => _CompanyActivityScreenState();
}

class _CompanyActivityScreenState extends State<CompanyActivityScreen> {
  final _repo = ReportsRepository();
  CompanySummaryReport? _summary;
  bool _loading = true;
  String? _error;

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
      final s = await _repo.getCompanySummary();
      if (!mounted) return;
      setState(() {
        _summary = s;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = SettingsRepository.instance.notifier.value.currencySymbol;
    final s = _summary;
    final netProfit = s == null ? 0 : (s.totalSales - s.totalPurchases - s.totalExpenses);
    return Scaffold(
      appBar: AppBar(title: const Text('نشاط الشركة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : s == null
                  ? const Center(child: Text('لا توجد بيانات'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _row('إجمالي المبيعات', AppFormatters.formatMoneyMinor(s.totalSales, symbol: symbol)),
                          _row('إجمالي المشتريات', AppFormatters.formatMoneyMinor(s.totalPurchases, symbol: symbol)),
                          _row('إجمالي المصروفات', AppFormatters.formatMoneyMinor(s.totalExpenses, symbol: symbol)),
                          _row('رصيد الصندوق', AppFormatters.formatMoneyMinor(s.cashBalance, symbol: symbol)),
                          _row('ذمم العملاء (مدين)', AppFormatters.formatMoneyMinor(s.totalReceivable, symbol: symbol)),
                          _row('ذمم الموردين (دائن)', AppFormatters.formatMoneyMinor(s.totalPayable, symbol: symbol)),
                          _row('صافي الربح التقديري', AppFormatters.formatMoneyMinor(netProfit, symbol: symbol)),
                        ],
                      ),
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
