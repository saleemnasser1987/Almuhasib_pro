import 'package:flutter/material.dart';
import 'accounts_screen.dart';
import 'add_category_screen.dart';
import 'add_product_screen.dart';
import 'cashbox_screen.dart';
import 'company_activity_screen.dart';
import 'customers_screen.dart';
import 'employees_screen.dart';
import 'expenses_screen.dart';
import 'inventory_screen.dart';
import 'maintenance_screen.dart';
import 'parts_screen.dart';
import 'party_screen.dart';
import 'purchase_invoice_screen.dart';
import 'reports_screen.dart';
import 'sales_invoice_screen.dart';
import 'settings_screen.dart';
import 'suppliers_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF090A0D);
    const card = Color(0xFF13161D);
    const gold = Color(0xFFD4AF37);
    const green = Color(0xFF00D99A);
    const blue = Color(0xFF2196F3);
    const amber = Color(0xFFFFB020);
    const red = Color(0xFFFF2D55);

    final featured = [
      (
        title: 'إدارة الحسابات',
        subtitle: 'قيود اليومية • دليل الحسابات • PDF',
        icon: Icons.account_balance_wallet,
        color: gold,
        screen: const AccountsScreen(),
      ),
      (
        title: 'ورشة الصيانة',
        subtitle: 'صيانة الزبائن وجوالات المحل',
        icon: Icons.build_circle,
        color: green,
        screen: const MaintenanceScreen(),
      ),
      (
        title: 'قطع الغيار',
        subtitle: 'المخزون والتشليح وتفكيك الجوالات',
        icon: Icons.memory,
        color: blue,
        screen: const PartsScreen(),
      ),
    ];

    final allModules = [
      ('فاتورة مبيعات', Icons.point_of_sale, green, const SalesInvoiceScreen()),
      ('فاتورة مشتريات', Icons.shopping_bag, blue, const PurchaseInvoiceScreen()),
      ('المخزون', Icons.inventory_2, gold, const InventoryScreen()),
      ('إضافة منتج', Icons.add_box, green, const AddProductScreen()),
      ('إضافة تصنيف', Icons.category, amber, const AddCategoryScreen()),
      ('الصندوق', Icons.savings, gold, const CashboxScreen()),
      ('المصروفات', Icons.receipt_long, red, const ExpensesScreen()),
      ('العملاء', Icons.people, blue, const CustomersScreen()),
      ('الموردون', Icons.local_shipping, amber, const SuppliersScreen()),
      ('الموظفون', Icons.badge, green, const EmployeesScreen()),
      (
        'كشف طرف',
        Icons.account_box,
        gold,
        const PartyScreen(
          title: 'كشف حساب طرف',
          partyType: 'customer',
        ),
      ),
      ('التقارير', Icons.bar_chart, blue, const ReportsScreen()),
      ('نشاط الشركة', Icons.timeline, amber, const CompanyActivityScreen()),
      ('الإعدادات', Icons.settings, Colors.white70, const SettingsScreen()),
    ];

    void open(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'المحاسب برو',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ...featured.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () => open(t.screen),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.color.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: t.color.withValues(alpha: 0.16),
                          child: Icon(t.icon, color: t.color),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                t.subtitle,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_left, color: gold),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'باقي شاشات النظام',
              style: TextStyle(
                color: gold,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: allModules.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 2.35,
              ),
              itemBuilder: (context, i) {
                final (title, icon, color, screen) = allModules[i];
                return InkWell(
                  onTap: () => open(screen),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, color: color, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
