import 'package:flutter/material.dart';
import '../repositories/reports_repository.dart';

class CompanyActivityScreen extends StatelessWidget {
  const CompanyActivityScreen({super.key});

  String _fmtMinor(int minor) => (minor / 100).toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final repo = ReportsRepository();
    return Scaffold(
      appBar: AppBar(title: const Text('حركة الشركة')),
      body: FutureBuilder<CompanySummaryReport>(
        future: repo.getCompanySummary(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting || !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('تعذر تحميل حركة الشركة: ${snapshot.error}'));
          }
          final s = snapshot.data!;
          final rows = [
            ('إجمالي المبيعات', s.salesTotalMinor),
            ('إجمالي المشتريات', s.purchasesTotalMinor),
            ('إجمالي المصروفات', s.expensesTotalMinor),
            ('إجمالي الصندوق', s.cashBalanceMinor),
            ('الديون لنا (عند العملاء)', s.receivablesMinor),
            ('الديون علينا (للموردين)', s.payablesMinor),
            ('صافي الأرباح', s.netProfitMinor),
          ];
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: rows.length,
            itemBuilder: (_, i) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(rows[i].$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: Text(
                  '${_fmtMinor(rows[i].$2)} ر.ي',
                  style: const TextStyle(color: Colors.lightBlueAccent, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
