import 'package:flutter/material.dart';
import '../repositories/settings_repository.dart';
import '../theme/app_theme.dart';
import 'sales_invoice_screen.dart';
import 'purchase_invoice_screen.dart';
import 'inventory_screen.dart';
import 'customers_screen.dart';
import 'suppliers_screen.dart';
import 'cashbox_screen.dart';
import 'expenses_screen.dart';
import 'accounts_screen.dart';
import 'company_activity_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      _MenuItem('فاتورة مبيعات', Icons.point_of_sale, () => const SalesInvoiceScreen()),
      _MenuItem('فاتورة مشتريات', Icons.shopping_cart, () => const PurchaseInvoiceScreen()),
      _MenuItem('المخزن', Icons.storefront, () => const InventoryScreen()),
      _MenuItem('العملاء', Icons.people, () => const CustomersScreen()),
      _MenuItem('الموردين', Icons.local_shipping, () => const SuppliersScreen()),
      _MenuItem('الصندوق', Icons.account_balance_wallet, () => const CashboxScreen()),
      _MenuItem('المصروفات', Icons.money_off, () => const ExpensesScreen()),
      _MenuItem('إدارة الحسابات', Icons.account_balance, () => const AccountsScreen()),
      _MenuItem('حركة الشركة', Icons.analytics, () => const CompanyActivityScreen()),
      _MenuItem('التقارير', Icons.bar_chart, () => const ReportsScreen()),
      _MenuItem('الإعدادات', Icons.settings, () => const SettingsScreen()),
    ];

    return Scaffold(
      appBar: AppBar(
        title: ValueListenableBuilder<AppSettings>(
          valueListenable: SettingsRepository.instance.notifier,
          builder: (_, settings, __) => Text(
            settings.appLabel.trim().isEmpty ? AppTheme.appName : settings.appLabel,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: GridView.builder(
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.25,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => item.page()),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardDark,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(item.icon, size: 40, color: AppTheme.accentLight),
                    const SizedBox(height: 10),
                    Text(
                      item.title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MenuItem {
  final String title;
  final IconData icon;
  final Widget Function() page;
  _MenuItem(this.title, this.icon, this.page);
}
