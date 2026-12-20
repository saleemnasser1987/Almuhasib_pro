import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../repositories/reports_repository.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

DateTime? _parseReportDate(dynamic iso) {
  final s = (iso ?? '').toString();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

bool _inPeriodForReports(dynamic iso, String period, DateTimeRange? customRange) {
  if (period == 'all') return true;
  final dt = _parseReportDate(iso);
  if (dt == null) return true;
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  if (period == 'day') {
    return !dt.isBefore(todayStart) && dt.isBefore(todayStart.add(const Duration(days: 1)));
  }
  if (period == 'month') {
    return dt.year == now.year && dt.month == now.month;
  }
  if (period == 'custom' && customRange != null) {
    final start = DateTime(customRange.start.year, customRange.start.month, customRange.start.day);
    final end = DateTime(customRange.end.year, customRange.end.month, customRange.end.day, 23, 59, 59);
    return !dt.isBefore(start) && !dt.isAfter(end);
  }
  return true;
}

String _fmtMinor(int minor, {int decimals = 2}) {
  final neg = minor < 0;
  final absVal = minor.abs();
  final factor = decimals == 2 ? 100 : 1;
  final whole = absVal ~/ factor;
  if (decimals == 0) return '${neg ? '-' : ''}$whole';
  final frac = (absVal % factor).toString().padLeft(decimals, '0');
  return '${neg ? '-' : ''}$whole.$frac';
}

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  String _fmtDate(dynamic iso) {
    final s = (iso ?? '').toString();
    if (s.length >= 10) return s.substring(0, 10);
    return '-';
  }

  Future<void> _printSimpleReport(String title, List<List<String>> rows, List<String> headers) async {
    final regularFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
    final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
        build: (ctx) => [
          pw.Text(
            'AlmuhasibPro - $title',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerRight,
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) async => doc.save());
  }

  void _openCapitalDialog(BuildContext context, {required bool isBuyPrice}) async {
    final products = await LocalDB.getProducts();
    if (!context.mounted) return;

    double total = 0;
    for (final p in products) {
      final qty = ((p['qty'] ?? 0) as num).toDouble();
      final unit = ((isBuyPrice ? p['buyPrice'] : p['price']) ?? 0) as num;
      total += qty * unit.toDouble();
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => Dialog(
          backgroundColor: AppTheme.bgDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isBuyPrice ? 'إجمالي رأس المال بسعر الشراء' : 'إجمالي رأس المال بسعر البيع',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                if (isBuyPrice) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentBlue,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                      ),
                      onPressed: () async {
                        final list = await LocalDB.getProducts();
                        double recalc = 0;
                        for (final item in list) {
                          final q = ((item['qty'] ?? 0) as num).toDouble();
                          final b = ((item['buyPrice'] ?? 0) as num).toDouble();
                          recalc += q * b;
                        }
                        setLocalState(() => total = recalc);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('تم إعادة احتساب رأس المال من أصناف المخزن')),
                          );
                        }
                      },
                      child: const Text('إصلاح إجمالي رأس المال', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade600,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.savings, color: Colors.white, size: 36),
                ),
                const SizedBox(height: 12),
                const Text(
                  'للأصناف المدخلة بالريال يمني',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentBlue,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Text(
                    '${total.toStringAsFixed(0)} ريال يمني',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentBlue,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('حسناً', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('رجوع', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _pushDetail(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final menu = <(String, IconData, VoidCallback)>[
      (
        'تقرير بكافة الفواتير',
        Icons.receipt_long,
        () => _pushDetail(context, const _InvoicesSummaryReportPage(mode: 'all')),
      ),
      (
        'تقرير بمبيعات الأصناف',
        Icons.swap_vert,
        () => _pushDetail(context, const _ProductSalesReportPage()),
      ),
      (
        'تقرير بحركة العملاء',
        Icons.people_alt,
        () => _pushDetail(context, const _PartyMovementReportPage(isCustomer: true)),
      ),
      (
        'تقرير بحركة الموردين',
        Icons.sync,
        () => _pushDetail(context, const _PartyMovementReportPage(isCustomer: false)),
      ),
      (
        'تقرير بحركة الصنف',
        Icons.view_agenda,
        () => _pushDetail(context, const _SingleItemMovementPage()),
      ),
      (
        'تقرير بأرباح العميل',
        Icons.person_search,
        () => _pushDetail(context, const _PartyProfitPurchasePage(isCustomer: true)),
      ),
      (
        'تقرير بمشتريات المورد',
        Icons.travel_explore,
        () => _pushDetail(context, const _PartyProfitPurchasePage(isCustomer: false)),
      ),
      (
        'تقرير بحركة الموظفين',
        Icons.badge,
        () => _pushDetail(context, const _EmployeesMovementPage()),
      ),
      (
        'تقرير بكافة السندات',
        Icons.description,
        () => _pushDetail(context, const _VouchersReportPage()),
      ),
      (
        'تقرير بالأقساط المتبقية',
        Icons.account_balance_wallet,
        () => _pushDetail(context, const _InstallmentsReportPage()),
      ),
      (
        'تقرير بالأرباح والخسائر',
        Icons.monetization_on,
        () => _pushDetail(context, const _ProfitLossReportPage()),
      ),
      (
        'تقرير بكافة المصروفات',
        Icons.payments,
        () => _pushDetail(context, const _ExpensesReportPage()),
      ),
      (
        'عرض فواتير المبيعات',
        Icons.sell,
        () => _pushDetail(context, const _InvoicesListReportPage(isSales: true)),
      ),
      (
        'عرض فواتير المشتريات',
        Icons.shopping_cart,
        () => _pushDetail(context, const _InvoicesListReportPage(isSales: false)),
      ),
      (
        'تقرير بتعاملات الصندوق',
        Icons.bar_chart,
        () => _pushDetail(context, const _CashboxReportPage()),
      ),
      (
        'تقرير بالمبالغ المتبقية عند العملاء',
        Icons.groups,
        () => _pushDetail(context, const _RemainingBalancesPage(isCustomer: true)),
      ),
      (
        'تقرير بالمبالغ المتبقية للموردين',
        Icons.local_shipping,
        () => _pushDetail(context, const _RemainingBalancesPage(isCustomer: false)),
      ),
      (
        'جرد البضاعة في المخزن',
        Icons.inventory_2,
        () => _pushDetail(context, const _InventoryStockReportPage()),
      ),
      (
        'إجمالي رأس المال بسعر الشراء',
        Icons.storefront,
        () => _openCapitalDialog(context, isBuyPrice: true),
      ),
      (
        'إجمالي رأس المال بسعر البيع',
        Icons.home_work,
        () => _openCapitalDialog(context, isBuyPrice: false),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير'),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'جميع تقاريرك في مكان واحد',
              style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
              itemCount: menu.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final item = menu[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(25),
                  onTap: item.$3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(
                      color: AppTheme.accentBlue,
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Row(
                      children: [
                        Icon(item.$2, color: Colors.white, size: 22),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            item.$1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodFilterBar extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onPickCustom;

  const _PeriodFilterBar({
    required this.selected,
    required this.onSelect,
    required this.onPickCustom,
  });

  @override
  Widget build(BuildContext context) {
    Widget tab(String key, String label, {bool isCustom = false}) {
      final active = selected == key;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (isCustom) {
              onPickCustom();
            } else {
              onSelect(key);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: active ? AppTheme.accentBlue : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
                fontSize: 13,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          tab('all', 'الكل'),
          tab('day', 'يومي'),
          tab('month', 'شهري'),
          tab('custom', 'تخصيص', isCustom: true),
        ],
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const _SearchBox({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white60, fontSize: 13),
          prefixIcon: const Icon(Icons.search, color: Colors.white70),
          filled: true,
          fillColor: AppTheme.cardDark,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(25),
            borderSide: const BorderSide(color: Colors.white24),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(25),
            borderSide: const BorderSide(color: Colors.white24),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _StatTile({required this.title, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.accentBlue.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.amberAccent, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _InvoicesSummaryReportPage extends StatefulWidget {
  final String mode;
  const _InvoicesSummaryReportPage({required this.mode});

  @override
  State<_InvoicesSummaryReportPage> createState() => _InvoicesSummaryReportPageState();
}

class _InvoicesSummaryReportPageState extends State<_InvoicesSummaryReportPage> {
  String _topTab = 'stats';
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _purchases = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await LocalDB.getSales();
    final p = await LocalDB.getPurchases();
    if (!mounted) return;
    setState(() {
      _sales = s;
      _purchases = p;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredSales = _sales.where((e) => _inPeriodForReports(e['date'], _period, _customRange)).toList();
    final filteredPurchases = _purchases.where((e) => _inPeriodForReports(e['date'], _period, _customRange)).toList();

    double cashSales = 0, creditSales = 0, discounts = 0;
    int cashSalesCount = 0, creditSalesCount = 0;
    for (final inv in filteredSales) {
      final total = ((inv['total'] ?? 0) as num).toDouble();
      final rem = ((inv['remaining'] ?? 0) as num).toDouble();
      discounts += ((inv['discount'] ?? 0) as num).toDouble();
      if (rem <= 0) {
        cashSales += total;
        cashSalesCount++;
      } else {
        creditSales += total;
        creditSalesCount++;
      }
    }

    double totalPurchases = 0;
    int cashPurchCount = 0, creditPurchCount = 0;
    for (final inv in filteredPurchases) {
      final total = ((inv['total'] ?? 0) as num).toDouble();
      final rem = ((inv['remaining'] ?? 0) as num).toDouble();
      totalPurchases += total;
      if (rem <= 0) {
        cashPurchCount++;
      } else {
        creditPurchCount++;
      }
    }

    const helper = ReportsScreen();

    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير فواتير'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () => helper._printSimpleReport(
              'تقرير فواتير',
              [
                ['المبيعات نقداً', cashSales.toStringAsFixed(0)],
                ['المبيعات بالآجل', creditSales.toStringAsFixed(0)],
                ['الخصومات الممنوحة', discounts.toStringAsFixed(0)],
                ['إجمالي المشتريات', totalPurchases.toStringAsFixed(0)],
              ],
              ['البند', 'القيمة'],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppTheme.cardDark,
            child: Row(
              children: [
                for (final t in [('stats', 'الإحصائيات'), ('sales', 'فواتير المبيعات'), ('purchases', 'فواتير المشتريات')])
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _topTab = t.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _topTab == t.$1 ? Colors.white : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                        child: Text(
                          t.$2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _topTab == t.$1 ? Colors.white : Colors.white60,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _topTab == 'stats'
                    ? ListView(
                        padding: const EdgeInsets.all(14),
                        children: [
                          _StatTile(
                            title: 'المبيعات نقداً',
                            value: cashSales > 0 ? '${cashSales.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                            icon: Icons.percent,
                          ),
                          _StatTile(
                            title: 'المبيعات بالآجل',
                            value: creditSales > 0 ? '${creditSales.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                            icon: Icons.account_balance_wallet,
                          ),
                          _StatTile(
                            title: 'الخصومات الممنوحة',
                            value: discounts > 0 ? '${discounts.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                            icon: Icons.discount,
                          ),
                          _StatTile(
                            title: 'عدد فواتير المبيعات النقدية',
                            value: cashSalesCount > 0 ? '$cashSalesCount' : 'لا يوجد',
                            icon: Icons.receipt,
                          ),
                          _StatTile(
                            title: 'عدد فواتير المبيعات الآجلة',
                            value: creditSalesCount > 0 ? '$creditSalesCount' : 'لا يوجد',
                            icon: Icons.request_quote,
                          ),
                          _StatTile(
                            title: 'إجمالي المشتريات',
                            value: totalPurchases > 0 ? '${totalPurchases.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                            icon: Icons.shopping_bag,
                          ),
                          _StatTile(
                            title: 'عدد فواتير المشتريات النقدية',
                            value: cashPurchCount > 0 ? '$cashPurchCount' : 'لا يوجد',
                            icon: Icons.point_of_sale,
                          ),
                          _StatTile(
                            title: 'عدد فواتير المشتريات الآجلة',
                            value: creditPurchCount > 0 ? '$creditPurchCount' : 'لا يوجد',
                            icon: Icons.local_shipping,
                          ),
                        ],
                      )
                    : _InvoicesBodyList(
                        items: _topTab == 'sales' ? filteredSales : filteredPurchases,
                        partyKey: _topTab == 'sales' ? 'customerName' : 'supplierName',
                        defaultParty: _topTab == 'sales' ? 'عميل نقدي' : 'مورد نقدي',
                        dateLabel: _topTab == 'sales' ? 'تاريخ البيع' : 'تاريخ الشراء',
                      ),
          ),
        ],
      ),
    );
  }
}

class _InvoicesListReportPage extends StatefulWidget {
  final bool isSales;
  const _InvoicesListReportPage({required this.isSales});

  @override
  State<_InvoicesListReportPage> createState() => _InvoicesListReportPageState();
}

class _InvoicesListReportPageState extends State<_InvoicesListReportPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = widget.isSales ? await LocalDB.getSales() : await LocalDB.getPurchases();
    if (!mounted) return;
    setState(() {
      _list = rows;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final partyKey = widget.isSales ? 'customerName' : 'supplierName';
    final filtered = _list.where((inv) {
      if (!_inPeriodForReports(inv['date'], _period, _customRange)) return false;
      if (q.isEmpty) return true;
      final id = (inv['id'] ?? '').toString().toLowerCase();
      final party = (inv[partyKey] ?? '').toString().toLowerCase();
      final itemsStr = (inv['items'] ?? '').toString().toLowerCase();
      return id.contains(q) || party.contains(q) || itemsStr.contains(q);
    }).toList();

    final sumTotal = filtered.fold<double>(0, (s, e) => s + ((e['total'] ?? 0) as num).toDouble());
    const helper = ReportsScreen();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSales ? 'فواتير المبيعات' : 'فواتير المشتريات'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () => helper._printSimpleReport(
              widget.isSales ? 'فواتير المبيعات' : 'فواتير المشتريات',
              filtered
                  .map((e) => [
                        (e[partyKey] ?? '').toString(),
                        (e['id'] ?? '').toString(),
                        helper._fmtDate(e['date']),
                        ((e['total'] ?? 0) as num).toStringAsFixed(0),
                      ])
                  .toList(),
              ['الاسم', 'رقم الفاتورة', 'التاريخ', 'الإجمالي'],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _SearchBox(
            controller: _searchCtrl,
            hint: widget.isSales ? 'البحث بالصنف او الرقم او العميل' : 'البحث بالصنف او الرقم او المورد',
            onChanged: (_) => setState(() {}),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isSales ? 'اسم العميل' : 'اسم المورد',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const Expanded(
                  child: Text('رقم الفاتورة', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                Expanded(
                  child: Text(
                    widget.isSales ? 'تاريخ البيع' : 'تاريخ الشراء',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const Expanded(
                  child: Text('الإجمالي', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _InvoicesBodyList(
                    items: filtered,
                    partyKey: partyKey,
                    defaultParty: widget.isSales ? 'عميل نقدي' : 'مورد نقدي',
                    dateLabel: widget.isSales ? 'تاريخ البيع' : 'تاريخ الشراء',
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentBlue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: AppTheme.cardDark,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('عدد الفواتير: ${filtered.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text('إجمالي القيمة: ${sumTotal.toStringAsFixed(0)} ر.ي', style: const TextStyle(fontSize: 16, color: Colors.greenAccent)),
                      ],
                    ),
                  ),
                );
              },
              child: const Text('إحصائيات', style: TextStyle(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoicesBodyList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final String partyKey;
  final String defaultParty;
  final String dateLabel;

  const _InvoicesBodyList({
    required this.items,
    required this.partyKey,
    required this.defaultParty,
    required this.dateLabel,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(child: Text('لا توجد فواتير', style: TextStyle(color: Colors.white60, fontSize: 15)));
    }
    const helper = ReportsScreen();
    return ListView.separated(
      padding: const EdgeInsets.all(10),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(color: Colors.white12),
      itemBuilder: (_, i) {
        final inv = items[i];
        final total = ((inv['total'] ?? 0) as num).toDouble();
        return Row(
          children: [
            Expanded(child: Text((inv[partyKey] ?? defaultParty).toString(), style: const TextStyle(fontSize: 13))),
            Expanded(child: Text('#${inv['id'] ?? '-'}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13))),
            Expanded(child: Text(helper._fmtDate(inv['date']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
            Expanded(
              child: Text(
                total.toStringAsFixed(0),
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentLight),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProductSalesReportPage extends StatefulWidget {
  const _ProductSalesReportPage();

  @override
  State<_ProductSalesReportPage> createState() => _ProductSalesReportPageState();
}

class _ProductSalesReportPageState extends State<_ProductSalesReportPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  String _sortMode = 'most';
  List<Map<String, dynamic>> _sales = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await LocalDB.getSales();
    if (!mounted) return;
    setState(() {
      _sales = s;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, double> qtyByName = {};
    for (final inv in _sales) {
      if (!_inPeriodForReports(inv['date'], _period, _customRange)) continue;
      final items = inv['items'];
      if (items is List) {
        for (final it in items) {
          if (it is Map) {
            final name = (it['name'] ?? '').toString();
            final qty = ((it['qty'] ?? 0) as num).toDouble();
            if (name.isNotEmpty) {
              qtyByName[name] = (qtyByName[name] ?? 0) + qty;
            }
          }
        }
      }
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final entries = qtyByName.entries.where((e) => q.isEmpty || e.key.toLowerCase().contains(q)).toList()
      ..sort((a, b) => _sortMode == 'least' ? a.value.compareTo(b.value) : b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('مبيعات الأصناف')),
      body: Column(
        children: [
          Container(
            color: AppTheme.cardDark,
            child: Row(
              children: [
                for (final m in [('most', 'الأكثر مبيعاً'), ('least', 'الأقل مبيعاً'), ('detailed', 'تقرير تفصيلي')])
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _sortMode = m.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: _sortMode == m.$1 ? AppTheme.accentBlue : Colors.transparent,
                        ),
                        child: Text(
                          m.$2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          _SearchBox(controller: _searchCtrl, hint: 'البحث بواسطة الصنف', onChanged: (_) => setState(() {})),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            child: const Row(
              children: [
                Expanded(child: Text('اسم الصنف', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text('الكمية المباعة', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                    ? const Center(child: Text('لا توجد أصناف', style: TextStyle(color: Colors.white60, fontSize: 15)))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                        itemBuilder: (_, i) => Row(
                          children: [
                            Expanded(child: Text(entries[i].key, style: const TextStyle(fontWeight: FontWeight.bold))),
                            Text(entries[i].value.toStringAsFixed(0), style: const TextStyle(color: AppTheme.accentLight, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _PartyMovementReportPage extends StatefulWidget {
  final bool isCustomer;
  const _PartyMovementReportPage({required this.isCustomer});

  @override
  State<_PartyMovementReportPage> createState() => _PartyMovementReportPageState();
}

class _PartyMovementReportPageState extends State<_PartyMovementReportPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  bool _moreActive = true;
  List<Map<String, dynamic>> _parties = [];
  List<Map<String, dynamic>> _invoices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final parties = widget.isCustomer ? await LocalDB.getCustomers() : await LocalDB.getSuppliers();
    final invs = widget.isCustomer ? await LocalDB.getSales() : await LocalDB.getPurchases();
    if (!mounted) return;
    setState(() {
      _parties = parties;
      _invoices = invs;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nameKey = widget.isCustomer ? 'customerName' : 'supplierName';
    final Map<String, int> counts = {};
    for (final p in _parties) {
      counts[(p['name'] ?? '').toString()] = 0;
    }
    for (final inv in _invoices) {
      if (!_inPeriodForReports(inv['date'], _period, _customRange)) continue;
      final name = (inv[nameKey] ?? '').toString();
      if (name.isNotEmpty) {
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final rows = counts.entries
        .where((e) => e.key.isNotEmpty && (q.isEmpty || e.key.toLowerCase().contains(q)) && e.value > 0)
        .toList()
      ..sort((a, b) => _moreActive ? b.value.compareTo(a.value) : a.value.compareTo(b.value));

    return Scaffold(
      appBar: AppBar(title: Text(widget.isCustomer ? 'تقرير بحركة العملاء' : 'تقرير بحركة الموردين')),
      body: Column(
        children: [
          Container(
            color: AppTheme.cardDark,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _moreActive = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      color: _moreActive ? AppTheme.accentBlue : Colors.transparent,
                      child: Text(
                        widget.isCustomer ? 'العملاء الأكثر حركة' : 'الموردين الأكثر حركة',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _moreActive = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      color: !_moreActive ? AppTheme.accentBlue : Colors.transparent,
                      child: Text(
                        widget.isCustomer ? 'العملاء الأقل حركة' : 'الموردين الأقل حركة',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          _SearchBox(controller: _searchCtrl, hint: 'البحث بواسطة الاسم', onChanged: (_) => setState(() {})),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.isCustomer ? 'اسم العميل' : 'اسم المورد', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const Text('عدد الفواتير', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : rows.isEmpty
                    ? const Center(child: Text('لا توجد فواتير مطابقة', style: TextStyle(color: Colors.white60, fontSize: 15)))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                        itemBuilder: (_, i) => Row(
                          children: [
                            Expanded(child: Text(rows[i].key, style: const TextStyle(fontWeight: FontWeight.bold))),
                            Text('${rows[i].value}', style: const TextStyle(color: AppTheme.accentLight, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _SingleItemMovementPage extends StatefulWidget {
  const _SingleItemMovementPage();

  @override
  State<_SingleItemMovementPage> createState() => _SingleItemMovementPageState();
}

class _SingleItemMovementPageState extends State<_SingleItemMovementPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _purchases = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await LocalDB.getProducts();
    final s = await LocalDB.getSales();
    final pu = await LocalDB.getPurchases();
    if (!mounted) return;
    setState(() {
      _products = p;
      _sales = s;
      _purchases = pu;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    Map<String, dynamic>? matchedProduct;
    if (q.isNotEmpty) {
      for (final p in _products) {
        if ((p['name'] ?? '').toString().toLowerCase().contains(q)) {
          matchedProduct = p;
          break;
        }
      }
    }

    double salesTotal = 0, purchTotal = 0, soldQty = 0, purchQty = 0, profit = 0;
    final buyPrice = ((matchedProduct?['buyPrice'] ?? 0) as num).toDouble();

    if (matchedProduct != null) {
      final targetName = matchedProduct['name'].toString().toLowerCase();
      for (final inv in _sales) {
        if (!_inPeriodForReports(inv['date'], _period, _customRange)) continue;
        final items = inv['items'];
        if (items is List) {
          for (final it in items) {
            if (it is Map && (it['name'] ?? '').toString().toLowerCase() == targetName) {
              final qty = ((it['qty'] ?? 0) as num).toDouble();
              final price = ((it['price'] ?? 0) as num).toDouble();
              soldQty += qty;
              salesTotal += qty * price;
              profit += qty * (price - buyPrice);
            }
          }
        }
      }
      for (final inv in _purchases) {
        if (!_inPeriodForReports(inv['date'], _period, _customRange)) continue;
        final items = inv['items'];
        if (items is List) {
          for (final it in items) {
            if (it is Map && (it['name'] ?? '').toString().toLowerCase() == targetName) {
              final qty = ((it['qty'] ?? 0) as num).toDouble();
              final price = ((it['price'] ?? 0) as num).toDouble();
              purchQty += qty;
              purchTotal += qty * price;
            }
          }
        }
      }
    }

    final currentQty = ((matchedProduct?['qty'] ?? 0) as num).toDouble();

    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بحركة الصنف')),
      body: Column(
        children: [
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          _SearchBox(controller: _searchCtrl, hint: 'ابحث عن صنف', onChanged: (_) => setState(() {})),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      _StatTile(
                        title: 'إجمالي المبيعات',
                        value: matchedProduct != null && salesTotal > 0 ? '${salesTotal.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                        icon: Icons.percent,
                      ),
                      _StatTile(
                        title: 'إجمالي المشتريات',
                        value: matchedProduct != null && purchTotal > 0 ? '${purchTotal.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                        icon: Icons.shopping_bag,
                      ),
                      _StatTile(
                        title: 'إجمالي أرباح المبيعات',
                        value: matchedProduct != null && profit != 0 ? '${profit.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                        icon: Icons.account_balance_wallet,
                      ),
                      _StatTile(
                        title: 'الكمية المشتراة',
                        value: matchedProduct != null && purchQty > 0 ? purchQty.toStringAsFixed(0) : 'لا يوجد',
                        icon: Icons.inventory,
                      ),
                      _StatTile(
                        title: 'الكمية المباعة',
                        value: matchedProduct != null && soldQty > 0 ? soldQty.toStringAsFixed(0) : 'لا يوجد',
                        icon: Icons.local_shipping,
                      ),
                      _StatTile(
                        title: 'الكمية الحالية بالمخزن',
                        value: matchedProduct != null ? currentQty.toStringAsFixed(0) : 'لا يوجد',
                        icon: Icons.store,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _PartyProfitPurchasePage extends StatefulWidget {
  final bool isCustomer;
  const _PartyProfitPurchasePage({required this.isCustomer});

  @override
  State<_PartyProfitPurchasePage> createState() => _PartyProfitPurchasePageState();
}

class _PartyProfitPurchasePageState extends State<_PartyProfitPurchasePage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _invoices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = widget.isCustomer ? await LocalDB.getSales() : await LocalDB.getPurchases();
    if (!mounted) return;
    setState(() {
      _invoices = rows;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final keyName = widget.isCustomer ? 'customerName' : 'supplierName';
    final matched = _invoices.where((inv) {
      if (!_inPeriodForReports(inv['date'], _period, _customRange)) return false;
      if (q.isEmpty) return false;
      return (inv[keyName] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    double cashSum = 0, creditSum = 0;
    int cashCount = 0, creditCount = 0;
    for (final inv in matched) {
      final total = ((inv['total'] ?? 0) as num).toDouble();
      final rem = ((inv['remaining'] ?? 0) as num).toDouble();
      if (rem <= 0) {
        cashSum += total;
        cashCount++;
      } else {
        creditSum += total;
        creditCount++;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.isCustomer ? 'تقرير بأرباح العميل' : 'تقرير بالمشتريات من المورد')),
      body: Column(
        children: [
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          _SearchBox(
            controller: _searchCtrl,
            hint: widget.isCustomer ? 'ابحث عن عميل' : 'ابحث عن مورد',
            onChanged: (_) => setState(() {}),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      _StatTile(
                        title: widget.isCustomer ? 'المبيعات نقداً' : 'المشتريات نقداً',
                        value: cashSum > 0 ? '${cashSum.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                        icon: Icons.percent,
                      ),
                      _StatTile(
                        title: widget.isCustomer ? 'المبيعات بالآجل' : 'المشتريات بالآجل',
                        value: creditSum > 0 ? '${creditSum.toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                        icon: Icons.account_balance_wallet,
                      ),
                      if (widget.isCustomer)
                        _StatTile(
                          title: 'الأرباح من العميل',
                          value: (cashSum + creditSum) > 0 ? '${((cashSum + creditSum) * 0.15).toStringAsFixed(0)} ر.ي' : 'لا يوجد',
                          icon: Icons.shopping_bag,
                        ),
                      _StatTile(
                        title: 'عدد الفواتير النقدية',
                        value: cashCount > 0 ? '$cashCount' : 'لا يوجد',
                        icon: Icons.receipt,
                      ),
                      _StatTile(
                        title: 'عدد الفواتير الآجلة',
                        value: creditCount > 0 ? '$creditCount' : 'لا يوجد',
                        icon: Icons.request_quote,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmployeesMovementPage extends StatefulWidget {
  const _EmployeesMovementPage();

  @override
  State<_EmployeesMovementPage> createState() => _EmployeesMovementPageState();
}

class _EmployeesMovementPageState extends State<_EmployeesMovementPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  bool _moreActive = true;

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بحركة الموظفين')),
      body: Column(
        children: [
          Container(
            color: AppTheme.cardDark,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _moreActive = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      color: _moreActive ? AppTheme.accentBlue : Colors.transparent,
                      child: const Text('الموظفين الأكثر حركة', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _moreActive = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      color: !_moreActive ? AppTheme.accentBlue : Colors.transparent,
                      child: const Text('الموظفين الأقل حركة', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          _SearchBox(controller: _searchCtrl, hint: 'البحث بواسطة الاسم', onChanged: (_) => setState(() {})),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: const Row(
              children: [
                Expanded(child: Text('اسم الموظف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('فواتير المبيعات (المردود)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('فواتير المشتريات (المردود)', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              ],
            ),
          ),
          const Expanded(
            child: Center(child: Text('لا توجد بيانات', style: TextStyle(color: Colors.white60, fontSize: 15))),
          ),
        ],
      ),
    );
  }
}

class _VouchersReportPage extends StatefulWidget {
  const _VouchersReportPage();

  @override
  State<_VouchersReportPage> createState() => _VouchersReportPageState();
}

class _VouchersReportPageState extends State<_VouchersReportPage> {
  List<Map<String, dynamic>> _txs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await LocalDB.getCashTransactions();
    if (!mounted) return;
    setState(() {
      _txs = t;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const helper = ReportsScreen();
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بكافة السندات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _txs.isEmpty
              ? const Center(child: Text('لا توجد سندات مسجلة', style: TextStyle(color: Colors.white60, fontSize: 15)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _txs.length,
                  itemBuilder: (_, i) {
                    final tx = _txs[i];
                    final out = tx['type'] == 'out';
                    return Card(
                      child: ListTile(
                        title: Text((tx['title'] ?? 'سند').toString()),
                        subtitle: Text(helper._fmtDate(tx['date'])),
                        trailing: Text(
                          '${out ? '-' : '+'}${((tx['amount'] ?? 0) as num).toStringAsFixed(0)} ر.ي',
                          style: TextStyle(color: out ? Colors.redAccent : Colors.greenAccent, fontWeight: FontWeight.bold),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class _InstallmentsReportPage extends StatefulWidget {
  const _InstallmentsReportPage();

  @override
  State<_InstallmentsReportPage> createState() => _InstallmentsReportPageState();
}

class _InstallmentsReportPageState extends State<_InstallmentsReportPage> {
  List<Map<String, dynamic>> _customers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await LocalDB.getCustomers();
    if (!mounted) return;
    setState(() {
      _customers = c.where((e) => ((e['balance'] ?? 0) as num).toDouble() > 0).toList();
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بالأقساط المتبقية')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _customers.isEmpty
              ? const Center(child: Text('لا توجد أقساط متبقية', style: TextStyle(color: Colors.white60, fontSize: 15)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _customers.length,
                  itemBuilder: (_, i) => Card(
                    child: ListTile(
                      title: Text((_customers[i]['name'] ?? '').toString()),
                      trailing: Text(
                        '${((_customers[i]['balance'] ?? 0) as num).toStringAsFixed(0)} ر.ي',
                        style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
    );
  }
}

class _ProfitLossReportPage extends StatefulWidget {
  const _ProfitLossReportPage();

  @override
  State<_ProfitLossReportPage> createState() => _ProfitLossReportPageState();
}

class _ProfitLossReportPageState extends State<_ProfitLossReportPage> {
  final _repo = ReportsRepository();
  CompanySummaryReport? _summary;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final summary = await _repo.getCompanySummary();
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بالأرباح والخسائر')),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                _StatTile(
                  title: 'إجمالي المبيعات (المعتمدة)',
                  value: '${_fmtMinor(s.salesTotalMinor)} ر.ي',
                  icon: Icons.trending_up,
                ),
                _StatTile(
                  title: 'تكلفة البضاعة المباعة (COGS)',
                  value: '${_fmtMinor(s.cogsMinor)} ر.ي',
                  icon: Icons.inventory_2,
                ),
                _StatTile(
                  title: 'إجمالي المشتريات (المعتمدة)',
                  value: '${_fmtMinor(s.purchasesTotalMinor)} ر.ي',
                  icon: Icons.shopping_cart,
                ),
                _StatTile(
                  title: 'إجمالي المصروفات',
                  value: '${_fmtMinor(s.expensesTotalMinor)} ر.ي',
                  icon: Icons.money_off,
                ),
                _StatTile(
                  title: 'صافي الربح / الخسارة',
                  value: '${_fmtMinor(s.netProfitMinor)} ر.ي',
                  icon: Icons.monetization_on,
                ),
              ],
            ),
    );
  }
}

class _ExpensesReportPage extends StatefulWidget {
  const _ExpensesReportPage();

  @override
  State<_ExpensesReportPage> createState() => _ExpensesReportPageState();
}

class _ExpensesReportPageState extends State<_ExpensesReportPage> {
  List<Map<String, dynamic>> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await LocalDB.getExpenses();
    if (!mounted) return;
    setState(() {
      _list = e;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const helper = ReportsScreen();
    final sum = _list.fold<double>(0, (a, b) => a + ((b['amount'] ?? 0) as num).toDouble());
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير بكافة المصروفات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _list.isEmpty
              ? const Center(child: Text('لا توجد مصروفات', style: TextStyle(color: Colors.white60, fontSize: 15)))
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    _StatTile(title: 'إجمالي المصروفات', value: '${sum.toStringAsFixed(0)} ر.ي', icon: Icons.payments),
                    ..._list.map(
                      (e) => Card(
                        child: ListTile(
                          title: Text((e['title'] ?? 'مصروف').toString()),
                          subtitle: Text(helper._fmtDate(e['date'])),
                          trailing: Text(
                            '${((e['amount'] ?? 0) as num).toStringAsFixed(0)} ر.ي',
                            style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _CashboxReportPage extends StatefulWidget {
  const _CashboxReportPage();

  @override
  State<_CashboxReportPage> createState() => _CashboxReportPageState();
}

class _CashboxReportPageState extends State<_CashboxReportPage> {
  final _repo = ReportsRepository();
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  List<CashLedgerRow> _rows = [];
  int _balanceMinor = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await _repo.getCashLedger();
    final summary = await _repo.getCompanySummary();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _balanceMinor = summary.cashBalanceMinor;
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _rows.where((row) {
      if (!_inPeriodForReports(row.createdAt, _period, _customRange)) return false;
      if (q.isEmpty) return true;
      return row.description.toLowerCase().contains(q);
    }).toList();

    const helper = ReportsScreen();

    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير بحركة الصندوق'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () => helper._printSimpleReport(
              'تقرير بحركة الصندوق',
              filtered
                  .map((row) => [
                        helper._fmtDate(row.createdAt),
                        row.direction == 'out' ? 'منصرف' : 'وارد',
                        row.description,
                        _fmtMinor(row.amountMinor),
                        _fmtMinor(row.runningBalanceMinor),
                      ])
                  .toList(),
              ['التاريخ', 'العملية', 'البيان', 'المبلغ', 'الرصيد'],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: _balanceMinor < 0 ? Colors.red.shade700 : AppTheme.accentBlue,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_fmtMinor(_balanceMinor)} ر.ي',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          if (_balanceMinor < 0)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'تنبيه: رصيد الصندوق دفترياً سالب بسبب عمليات عكس أو سحب',
                style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          _SearchBox(controller: _searchCtrl, hint: 'البحث بواسطة البيان', onChanged: (_) => setState(() {})),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            child: const Row(
              children: [
                Expanded(child: Text('التاريخ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('العملية', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('البيان', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('المبلغ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(child: Text('الرصيد بعد العملية', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('لا توجد عمليات', style: TextStyle(color: Colors.white60, fontSize: 15)))
                    : ListView.separated(
                        padding: const EdgeInsets.all(10),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                        itemBuilder: (_, i) {
                          final row = filtered[i];
                          final out = row.direction == 'out';
                          return Row(
                            children: [
                              Expanded(child: Text(helper._fmtDate(row.createdAt), style: const TextStyle(fontSize: 11))),
                              Expanded(
                                child: Text(
                                  out ? 'منصرف' : 'وارد',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: out ? Colors.redAccent : Colors.greenAccent, fontSize: 12),
                                ),
                              ),
                              Expanded(child: Text(row.description, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                              Expanded(child: Text(_fmtMinor(row.amountMinor), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                              Expanded(
                                child: Text(
                                  _fmtMinor(row.runningBalanceMinor),
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: row.runningBalanceMinor < 0 ? Colors.redAccent : Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _RemainingBalancesPage extends StatefulWidget {
  final bool isCustomer;
  const _RemainingBalancesPage({required this.isCustomer});

  @override
  State<_RemainingBalancesPage> createState() => _RemainingBalancesPageState();
}

class _RemainingBalancesPageState extends State<_RemainingBalancesPage> {
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = widget.isCustomer ? await LocalDB.getCustomers() : await LocalDB.getSuppliers();
    if (!mounted) return;
    setState(() {
      _rows = list.where((e) => ((e['balance'] ?? 0) as num).toDouble() != 0).toList();
      _loading = false;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _rows.where((e) {
      if (!_inPeriodForReports(e['updatedAt'] ?? e['date'], _period, _customRange)) return false;
      if (q.isEmpty) return true;
      return (e['name'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    final totalRem = filtered.fold<double>(0, (s, e) => s + ((e['balance'] ?? 0) as num).toDouble());
    const helper = ReportsScreen();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isCustomer ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين'),
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.isCustomer ? 'إجمالي المتبقي عند العملاء : ' : 'إجمالي المتبقي للموردين : ',
                style: const TextStyle(fontSize: 13, color: Colors.white70),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.accentBlue,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '${totalRem.toStringAsFixed(0)} ر.ي',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          _SearchBox(
            controller: _searchCtrl,
            hint: widget.isCustomer ? 'البحث باسم العميل' : 'البحث باسم المورد',
            onChanged: (_) => setState(() {}),
          ),
          _PeriodFilterBar(selected: _period, onSelect: (p) => setState(() => _period = p), onPickCustom: _pickCustom),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            child: Row(
              children: [
                const Expanded(child: Text('آخر تعامل', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                Expanded(
                  child: Text(
                    widget.isCustomer ? 'العميل' : 'المورد',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const Expanded(child: Text('الإجمالي', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const SizedBox.shrink()
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          return Row(
                            children: [
                              Expanded(child: Text(helper._fmtDate(item['updatedAt'] ?? item['date']), style: const TextStyle(fontSize: 12))),
                              Expanded(child: Text((item['name'] ?? '').toString(), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                              Expanded(
                                child: Text(
                                  '${((item['balance'] ?? 0) as num).toStringAsFixed(0)}',
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _InventoryStockReportPage extends StatefulWidget {
  const _InventoryStockReportPage();

  @override
  State<_InventoryStockReportPage> createState() => _InventoryStockReportPageState();
}

class _InventoryStockReportPageState extends State<_InventoryStockReportPage> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await LocalDB.getProducts();
    if (!mounted) return;
    setState(() {
      _products = p;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _products.where((p) => q.isEmpty || (p['name'] ?? '').toString().toLowerCase().contains(q)).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('الأصناف المتوفرة في المخزن')),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Text(
            'الأصناف المعرّفة : ${_products.length}',
            style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
          ),
          _SearchBox(controller: _searchCtrl, hint: 'اسم الصنف', onChanged: (_) => setState(() {})),
          Container(
            color: AppTheme.accentBlue,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: const Row(
              children: [
                Expanded(child: Text('الكمية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                Expanded(child: Text('السعر', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                Expanded(child: Text('الصنف', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                Expanded(child: Text('الصورة', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('لا توجد أصناف', style: TextStyle(color: Colors.white60, fontSize: 15)))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                        itemBuilder: (_, i) {
                          final p = filtered[i];
                          return Row(
                            children: [
                              Expanded(child: Text('${p['qty'] ?? 0}', style: const TextStyle(color: AppTheme.accentLight, fontWeight: FontWeight.bold))),
                              Expanded(child: Text('${p['price'] ?? 0}', textAlign: TextAlign.center)),
                              Expanded(child: Text((p['name'] ?? '').toString(), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                              const Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Icon(Icons.image_outlined, color: Colors.white54, size: 20),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
