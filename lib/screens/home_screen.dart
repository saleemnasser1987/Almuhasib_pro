import 'package:flutter/material.dart';
import '../widgets/dashboard_card.dart';
import '../repositories/parties_repository.dart';
import '../repositories/settings_repository.dart';
import '../theme/app_theme.dart';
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
import 'min_stock_screen.dart';
import 'parts_screen.dart';
import 'party_screen.dart';
import 'purchase_invoice_screen.dart';
import 'reports_screen.dart';
import 'sales_invoice_screen.dart';
import 'invoices_screen.dart';
import 'settings_screen.dart';
import 'statement_screen.dart';
import 'cash_transfer_screen.dart';
import 'money_accounts_screen.dart';
import 'profit_screen.dart';
import '../widgets/lock_gate.dart';
import 'label_screen.dart';
import 'stock_screen.dart';
import 'voucher_screen.dart';
import 'suppliers_screen.dart';

typedef _Module = (String, IconData, Widget);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Widget _primary(BuildContext context, String label, IconData icon, Color color,
          Color text, Widget page) =>
      Expanded(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: text,
            minimumSize: const Size.fromHeight(64),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _open(context, page),
          icon: Icon(icon),
          label: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        ),
      );

  List<Widget> _section(BuildContext context, String title, List<_Module> modules) => [
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, icon, page) in modules)
                SizedBox(
                  width: (box.maxWidth - 16) / 3,
                  child: Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(context, page),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                        child: Column(children: [
                          Icon(icon, color: Theme.of(context).colorScheme.secondary, size: 28),
                          const SizedBox(height: 8),
                          Text(label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, height: 1.2)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: isCashier,
        builder: (context, cashier, _) => cashier ? _cashierHome(context) : _managerHome(context),
      );

  Widget _cashierHome(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الكاشير'), actions: [
            IconButton(
                tooltip: 'قفل', icon: const Icon(Icons.lock), onPressed: () => lockNow.value++),
          ]),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            Row(children: [
              _primary(context, 'بيع جديد', Icons.point_of_sale, AppTheme.accentLight,
                  Colors.black87, const SalesInvoiceScreen()),
              const SizedBox(width: 10),
              _primary(context, 'الصيانة', Icons.build, AppTheme.accentBlue, Colors.white,
                  const MaintenanceScreen()),
            ]),
          ]),
        ),
      );

  Widget _managerHome(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: ValueListenableBuilder(
              valueListenable: SettingsRepository.instance.notifier,
              builder: (_, settings, __) => Text(settings.storeNameAr),
            ),
            actions: [
              IconButton(
                  tooltip: 'قفل',
                  icon: const Icon(Icons.lock),
                  onPressed: () => lockNow.value++),
              IconButton(
                tooltip: 'الإعدادات',
                icon: const Icon(Icons.settings),
                onPressed: () => _open(context, const SettingsScreen()),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const DashboardCard(),
              Row(children: [
                _primary(context, 'بيع جديد', Icons.point_of_sale, AppTheme.accentLight,
                    Colors.black87, const SalesInvoiceScreen()),
                const SizedBox(width: 10),
                _primary(context, 'شراء جديد', Icons.shopping_cart, AppTheme.accentBlue,
                    Colors.white, const PurchaseInvoiceScreen()),
              ]),
              ..._section(context, 'البضاعة', [
                ('طباعة الباركود', Icons.qr_code_2, const LabelScreen()),
                ('الجرد وحركة الأصناف', Icons.fact_check, const StockScreen()),
                ('المخزون', Icons.inventory_2, const InventoryScreen()),
                ('إضافة صنف', Icons.add_box, const AddProductScreen()),
                ('التصنيفات', Icons.category, const AddCategoryScreen()),
                ('قطع الغيار', Icons.build_circle, const PartsScreen()),
                ('حدود المخزون', Icons.notifications_active, const MinStockScreen()),
                ('الصيانة', Icons.build, const MaintenanceScreen()),
              ]),
              ..._section(context, 'المال', [
                ('تقرير الأرباح', Icons.trending_up, const ProfitScreen()),
                ('أرصدة الصناديق والبنوك', Icons.account_balance, const MoneyAccountsScreen()),
                ('إغلاق اليومية', Icons.move_up, const CashTransferScreen()),
                ('قبض وصرف', Icons.receipt, const VoucherScreen()),
                ('الصندوق', Icons.account_balance_wallet, const CashboxScreen()),
                ('الحسابات', Icons.menu_book, const AccountsScreen()),
                ('المصاريف', Icons.money_off, const ExpensesScreen()),
                ('التقارير', Icons.bar_chart, const ReportsScreen()),
                ('فواتير المبيعات والمرتجع', Icons.assignment_return, const InvoicesScreen()),
                ('فواتير الشراء والمرتجع', Icons.keyboard_return, const InvoicesScreen(purchase: true)),
              ]),
              ..._section(context, 'الأشخاص والمحل', [
                ('العملاء', Icons.people, const CustomersScreen()),
                ('الموردون', Icons.local_shipping, const SuppliersScreen()),
                ('الموظفون', Icons.badge, const EmployeesScreen()),
                ('طباعة كشف حساب', Icons.print, const StatementScreen()),
                ('نشاط الشركة', Icons.business, const CompanyActivityScreen()),
              ]),
            ],
          ),
        ),
      );
}
