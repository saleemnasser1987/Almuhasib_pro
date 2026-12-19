import 'package:flutter/material.dart';
import '../services/local_db.dart';

class CompanyActivityScreen extends StatelessWidget {
  const CompanyActivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حركة الشركة')),
      body: FutureBuilder<Map<String, double>>(
        future: LocalDB.getCompanySummary(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final s = snapshot.data!;
          final rows = [
            ('إجمالي المبيعات', s['sales'] ?? 0),
            ('إجمالي المشتريات', s['purchases'] ?? 0),
            ('إجمالي المصروفات', s['expenses'] ?? 0),
            ('إجمالي الصندوق', s['cash'] ?? 0),
            ('الديون لنا (عند العملاء)', s['receivables'] ?? 0),
            ('الديون علينا (للموردين)', s['payables'] ?? 0),
            ('صافي الأرباح', s['netProfit'] ?? 0),
          ];
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: rows.length,
            itemBuilder: (_, i) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(rows[i].$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: Text(
                  '${rows[i].$2.toStringAsFixed(0)} ر.ي',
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
