import 'package:flutter/material.dart';
import '../widgets/dashboard_card.dart';
import '../repositories/parties_repository.dart';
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
import 'sales_return_screen.dart';
import 'settings_screen.dart';
import 'suppliers_screen.dart';

const _bg = Color(0xFF090A0D);
const _card = Color(0xFF13161D);
const _gold = Color(0xFFD4AF37);
const _green = Color(0xFF00D99A);
const _red = Color(0xFFFF2D55);
const _blue = Color(0xFF2196F3);
const _amber = Color(0xFFFFB020);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final featured = [
      ('المبيعات', Icons.point_of_sale, _green, const SalesInvoiceScreen()),
      ('المشتريات', Icons.shopping_cart, _blue, const PurchaseInvoiceScreen()),
      ('الحسابات', Icons.menu_book, _gold, const AccountsScreen()),
      ('الصيانة', Icons.build, _amber, const MaintenanceScreen()),
      ('قطع الغيار', Icons.build_circle, _green, const PartsScreen()),
      ('المخزون', Icons.inventory_2, _blue, const InventoryScreen()),
      ('الصندوق', Icons.account_balance_wallet, _gold, const CashboxScreen()),
      ('التقارير', Icons.bar_chart, _green, const ReportsScreen()),
    ];

    final allModules = [
      ('مرتجع مبيعات', Icons.assignment_return, _red, const SalesReturnScreen()),
      ('مرتجع مشتريات', Icons.keyboard_return, _amber, const SalesReturnScreen(purchase: true)),
      ('التصنيفات', Icons.category, _gold, const AddCategoryScreen()),
      ('إضافة صنف', Icons.add_box, _green, const AddProductScreen()),
      ('العملاء', Icons.people, _blue, const CustomersScreen()),
      ('الموردون', Icons.local_shipping, _amber, const SuppliersScreen()),
      ('الموظفون', Icons.badge, _green, const EmployeesScreen()),
      ('المصاريف', Icons.money_off, _red, const ExpensesScreen()),
      ('نشاط الشركة', Icons.business, _blue, const CompanyActivityScreen()),
      ('الإعدادات', Icons.settings, _gold, const SettingsScreen()),
      (
        'كشف طرف',
        Icons.account_box,
        _gold,
        const PartyScreen(
          title: 'كشف حساب طرف',
          partyType: PartyType.customer,
        ),
      ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'نجم الجملة للهواتف الذكية',
            style: TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 18),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings, color: _gold),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DashboardCard(),
              const Text(
                'الوحدات الرئيسية',
                style: TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.6,
                children: featured.map((m) {
                  return Material(
                    color: _card,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => m.$4),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: m.$3.withOpacity(0.25)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(m.$2, color: m.$3, size: 28),
                            const SizedBox(height: 8),
                            Text(
                              m.$1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              const Text(
                'كل الوحدات',
                style: TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              // ✅ التصليح: Material بدل Container حول ListTile
              ...allModules.map((m) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: _card,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: m.$3.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(m.$2, color: m.$3, size: 20),
                      ),
                      title: Text(
                        m.$1,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      trailing: const Icon(Icons.arrow_back_ios, color: Colors.white38, size: 14),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => m.$4),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
