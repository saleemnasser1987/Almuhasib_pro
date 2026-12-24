import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../repositories/reports_repository.dart';
import '../repositories/settings_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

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

int _asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

List<Map<String, dynamic>> _asMapList(dynamic rows) {
  if (rows is! List) return const [];
  return rows.map((e) {
    if (e is Map<String, dynamic>) return e;
    if (e is Map) return Map<String, dynamic>.from(e);
    return <String, dynamic>{};
  }).toList();
}

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  static String _fmtDate(dynamic iso) {
    final s = (iso ?? '').toString();
    if (s.length >= 10) return s.substring(0, 10);
    return '-';
  }

  static Future<void> _printSimpleReport(String title, List<List<String>> rows, List<String> headers) async {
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
            '${AppTheme.appName} - $title',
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
    final repo = ReportsRepository();
    final settings = SettingsRepository.instance.notifier.value;
    final products = _asMapList(await repo.getInventoryStock());
    if (!context.mounted) return;

    int totalMinor = 0;
    for (final p in products) {
      final qtyMilli = _asInt(p['stock_milli']);
      final unitMinor = _asInt(isBuyPrice ? p['buy_price_minor'] : p['sell_price_minor']);
      totalMinor += ((qtyMilli * unitMinor) / 1000).round();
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
                        final list = _asMapList(await repo.getInventoryStock());
                        int recalcMinor = 0;
                        for (final item in list) {
                          final qMilli = _asInt(item['stock_milli']);
                          final cMinor = _asInt(item['buy_price_minor']);
                          recalcMinor += ((qMilli * cMinor) / 1000).round();
                        }
                        setLocalState(() => totalMinor = recalcMinor);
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
                Text(
                  'للأصناف المدخلة بال${settings.currencyName}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentBlue,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Text(
                    AppFormatters.formatMoneyMinor(totalMinor, symbol: settings.currencySymbol),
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
      ('تقرير بكافة الفواتير', Icons.receipt_long, () => _pushDetail(context, const _InvoicesSummaryReportPage(mode: 'all'))),
      ('تقرير بمبيعات الأصناف', Icons.swap_vert, () => _pushDetail(context, const _GenericReportPage(title: 'تقرير بمبيعات الأصناف', kind: 'product_sales'))),
      ('تقرير بكافة المصروفات', Icons.payments, () => _pushDetail(context, const _GenericReportPage(title: 'تقرير بكافة المصروفات', kind: 'expenses'))),
      ('عرض فواتير المبيعات', Icons.sell, () => _pushDetail(context, const _InvoicesSummaryReportPage(mode: 'sales'))),
      ('عرض فواتير المشتريات', Icons.shopping_cart, () => _pushDetail(context, const _InvoicesSummaryReportPage(mode: 'purchases'))),
      ('تقرير بتعاملات الصندوق', Icons.bar_chart, () => _pushDetail(context, const _GenericReportPage(title: 'تقرير بتعاملات الصندوق', kind: 'cashbox'))),
      ('تقرير بالأرباح والخسائر', Icons.monetization_on, () => _pushDetail(context, const _GenericReportPage(title: 'تقرير بالأرباح والخسائر', kind: 'pnl'))),
      ('تقرير بالمبالغ المتبقية عند العملاء', Icons.groups, () => _pushDetail(context, const _GenericReportPage(title: 'المبالغ المتبقية عند العملاء', kind: 'balances_customer'))),
      ('تقرير بالمبالغ المتبقية للموردين', Icons.local_shipping, () => _pushDetail(context, const _GenericReportPage(title: 'المبالغ المتبقية للموردين', kind: 'balances_supplier'))),
      ('جرد البضاعة في المخزن', Icons.inventory_2, () => _pushDetail(context, const _InventoryStockReportPage())),
      ('إجمالي رأس المال بسعر الشراء', Icons.storefront, () => _openCapitalDialog(context, isBuyPrice: true)),
      ('إجمالي رأس المال بسعر البيع', Icons.home_work, () => _openCapitalDialog(context, isBuyPrice: false)),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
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
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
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

  const _PeriodFilterBar({required this.selected, required this.onSelect, required this.onPickCustom});

  @override
  Widget build(BuildContext context) {
    Widget tab(String key, String label, {bool isCustom = false}) {
      final active = selected == key;
      return Expanded(
        child: GestureDetector(
          onTap: () => isCustom ? onPickCustom() : onSelect(key),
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
      decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(10)),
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

  const _SearchBox({required this.controller, required this.hint, required this.onChanged});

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
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: const BorderSide(color: Colors.white24)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: const BorderSide(color: Colors.white24)),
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
      decoration: BoxDecoration(color: AppTheme.accentBlue.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Icon(icon, color: Colors.amberAccent, size: 24),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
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
  final _repo = ReportsRepository();
  String _topTab = 'stats';
  String _period = 'all';
  DateTimeRange? _customRange;
  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _purchases = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.mode == 'sales') _topTab = 'sales';
    if (widget.mode == 'purchases') _topTab = 'purchases';
    _load();
  }

  Future<void> _load() async {
    try {
      final s = _asMapList(await _repo.getPostedSales());
      final p = _asMapList(await _repo.getPostedPurchases());
      if (!mounted) return;
      setState(() {
        _sales = s;
        _purchases = p;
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

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = SettingsRepository.instance.notifier.value.currencySymbol;
    final filteredSales = _sales.where((e) => _inPeriodForReports(e['created_at'], _period, _customRange)).toList();
    final filteredPurchases = _purchases.where((e) => _inPeriodForReports(e['created_at'], _period, _customRange)).toList();

    int cashSalesMinor = 0, creditSalesMinor = 0, discountsMinor = 0;
    int cashSalesCount = 0, creditSalesCount = 0;
    for (final inv in filteredSales) {
      final total = _asInt(inv['total_minor']);
      final paid = _asInt(inv['paid_minor']);
      discountsMinor += _asInt(inv['discount_minor']);
      if (total - paid <= 0) {
        cashSalesMinor += total;
        cashSalesCount++;
      } else {
        creditSalesMinor += total;
        creditSalesCount++;
      }
    }

    int totalPurchasesMinor = 0, cashPurchCount = 0, creditPurchCount = 0;
    for (final inv in filteredPurchases) {
      final total = _asInt(inv['total_minor']);
      final paid = _asInt(inv['paid_minor']);
      totalPurchasesMinor += total;
      if (total - paid <= 0) {
        cashPurchCount++;
      } else {
        creditPurchCount++;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير فواتير'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () => ReportsScreen._printSimpleReport(
              'تقرير فواتير',
              [
                ['المبيعات نقداً', AppFormatters.formatMoneyMinor(cashSalesMinor, symbol: symbol)],
                ['المبيعات بالآجل', AppFormatters.formatMoneyMinor(creditSalesMinor, symbol: symbol)],
                ['الخصومات الممنوحة', AppFormatters.formatMoneyMinor(discountsMinor, symbol: symbol)],
                ['إجمالي المشتريات', AppFormatters.formatMoneyMinor(totalPurchasesMinor, symbol: symbol)],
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
                              color: _topTab == t.$1 ? AppTheme.accentBlue : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Text(
                          t.$2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _topTab == t.$1 ? Colors.white : Colors.white70,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _PeriodFilterBar(
            selected: _period,
            onSelect: (p) => setState(() => _period = p),
            onPickCustom: _pickCustom,
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : _topTab == 'stats'
                        ? ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              _StatTile(
                                title: 'المبيعات نقداً ($cashSalesCount)',
                                value: AppFormatters.formatMoneyMinor(cashSalesMinor, symbol: symbol),
                                icon: Icons.payments,
                              ),
                              _StatTile(
                                title: 'المبيعات بالآجل ($creditSalesCount)',
                                value: AppFormatters.formatMoneyMinor(creditSalesMinor, symbol: symbol),
                                icon: Icons.schedule,
                              ),
                              _StatTile(
                                title: 'الخصومات الممنوحة',
                                value: AppFormatters.formatMoneyMinor(discountsMinor, symbol: symbol),
                                icon: Icons.discount,
                              ),
                              _StatTile(
                                title: 'إجمالي المشتريات ($cashPurchCount نقد / $creditPurchCount آجل)',
                                value: AppFormatters.formatMoneyMinor(totalPurchasesMinor, symbol: symbol),
                                icon: Icons.shopping_cart,
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: _topTab == 'sales' ? filteredSales.length : filteredPurchases.length,
                            itemBuilder: (_, i) {
                              final inv = _topTab == 'sales' ? filteredSales[i] : filteredPurchases[i];
                              return Card(
                                color: AppTheme.cardDark,
                                child: ListTile(
                                  title: Text('فاتورة #${inv['invoice_number'] ?? inv['id'] ?? ''}'),
                                  subtitle: Text('التاريخ: ${ReportsScreen._fmtDate(inv['created_at'])}'),
                                  trailing: Text(
                                    AppFormatters.formatMoneyMinor(_asInt(inv['total_minor']), symbol: symbol),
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

class _InventoryStockReportPage extends StatefulWidget {
  const _InventoryStockReportPage();
  @override
  State<_InventoryStockReportPage> createState() => _InventoryStockReportPageState();
}

class _InventoryStockReportPageState extends State<_InventoryStockReportPage> {
  final _repo = ReportsRepository();
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = _asMapList(await _repo.getInventoryStock());
      if (!mounted) return;
      setState(() {
        _items = rows;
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
    final filtered = _items.where((e) {
      if (_query.isEmpty) return true;
      return (e['name'] ?? '').toString().toLowerCase().contains(_query.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('جرد البضاعة في المخزن')),
      body: Column(
        children: [
          _SearchBox(controller: _searchCtrl, hint: 'بحث عن صنف...', onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final p = filtered[i];
                          return Card(
                            color: AppTheme.cardDark,
                            child: ListTile(
                              title: Text((p['name'] ?? '').toString()),
                              subtitle: Text(
                                'سعر الشراء: ${AppFormatters.formatMoneyMinor(_asInt(p['buy_price_minor']), symbol: symbol)} | '
                                'سعر البيع: ${AppFormatters.formatMoneyMinor(_asInt(p['sell_price_minor']), symbol: symbol)}',
                              ),
                              trailing: Text('الرصيد: ${AppFormatters.formatQtyMilli(_asInt(p['stock_milli']))}'),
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

class _GenericReportPage extends StatefulWidget {
  final String title;
  final String kind;
  const _GenericReportPage({required this.title, required this.kind});

  @override
  State<_GenericReportPage> createState() => _GenericReportPageState();
}

class _GenericReportPageState extends State<_GenericReportPage> {
  final _repo = ReportsRepository();
  final _searchCtrl = TextEditingController();
  String _period = 'all';
  DateTimeRange? _customRange;
  String _query = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<Map<String, dynamic>> data = const [];
    try {
      switch (widget.kind) {
        case 'product_sales':
          data = _asMapList(await _repo.getPostedSaleItems());
          break;
        case 'cashbox':
          final ledger = await _repo.getCashLedger();
          data = ledger
              .map((row) => <String, dynamic>{
                    'id': row.id,
                    'description': row.description ?? row.direction,
                    'amount_minor': row.amountMinor,
                    'running_balance_minor': row.runningBalanceMinor,
                    'created_at': row.createdAt,
                  })
              .toList();
          break;
        case 'pnl':
          final summary = await _repo.getCompanySummary();
          data = [
            <String, dynamic>{'name': 'إجمالي المبيعات', 'amount_minor': summary.totalSales},
            <String, dynamic>{'name': 'إجمالي المشتريات', 'amount_minor': summary.totalPurchases},
            <String, dynamic>{'name': 'إجمالي المصروفات', 'amount_minor': summary.totalExpenses},
            <String, dynamic>{'name': 'رصيد الصندوق', 'amount_minor': summary.cashBalance},
          ];
          break;
        case 'expenses':
          data = _asMapList(await _repo.getExpenses());
          break;
        case 'balances_customer':
          final balances = await _repo.getPartyBalances('customer');
          data = balances
              .map((b) => <String, dynamic>{'name': b.partyName, 'balance_minor': b.balanceMinor})
              .toList();
          break;
        case 'balances_supplier':
          final balances = await _repo.getPartyBalances('supplier');
          data = balances
              .map((b) => <String, dynamic>{'name': b.partyName, 'balance_minor': b.balanceMinor})
              .toList();
          break;
        default:
          data = _asMapList(await _repo.getPostedSales());
      }
      if (!mounted) return;
      setState(() {
        _rows = data;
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

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = SettingsRepository.instance.notifier.value.currencySymbol;
    final filtered = _rows.where((e) {
      if (!_inPeriodForReports(e['created_at'], _period, _customRange)) return false;
      if (_query.isEmpty) return true;
      return e.values.any((v) => (v ?? '').toString().toLowerCase().contains(_query.toLowerCase()));
    }).toList();

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          _PeriodFilterBar(
            selected: _period,
            onSelect: (p) => setState(() => _period = p),
            onPickCustom: _pickCustom,
          ),
          _SearchBox(controller: _searchCtrl, hint: 'بحث...', onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : filtered.isEmpty
                        ? const Center(child: Text('لا توجد بيانات متاحة'))
                        : ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final row = filtered[i];
                              final title = (row['name'] ?? row['description'] ?? row['reference'] ?? row['invoice_number'] ?? 'سجل #${i + 1}').toString();
                              final dateStr = ReportsScreen._fmtDate(row['created_at']);
                              final amt = row['amount_minor'] ?? row['balance_minor'] ?? row['total_minor'];
                              return Card(
                                color: AppTheme.cardDark,
                                child: ListTile(
                                  title: Text(title),
                                  subtitle: Text(dateStr == '-' ? row.toString() : 'التاريخ: $dateStr'),
                                  trailing: amt == null
                                      ? null
                                      : Text(AppFormatters.formatMoneyMinor(_asInt(amt), symbol: symbol)),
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
