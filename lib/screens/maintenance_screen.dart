import '../widgets/lock_gate.dart';
import '../widgets/money_account_picker.dart';
import 'purchase_invoice_screen.dart';
import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/database/app_database.dart';

const _bg = Color(0xFF0F2A2E);
const _card = Color(0xFF0F2A2E);
const _card2 = Color(0xFF0F2A2E);
const _gold = Color(0xFFF2B544);
const _green = Color(0xFF00D99A);
const _red = Color(0xFFFF2D55);
const _blue = Color(0xFF4FB3D9);
const _amber = Color(0xFFFFB020);

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'ورشة الصيانة والبرمجة 🔧',
            style: TextStyle(color: _gold, fontWeight: FontWeight.bold),
          ),
          leading: IconButton(
            icon: const Icon(Icons.close, color: _gold),
            onPressed: () => Navigator.of(context).pop(),
          ),
          bottom: TabBar(
            controller: _tab,
            indicatorColor: _gold,
            labelColor: _gold,
            unselectedLabelColor: Colors.white70,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold),
            tabs: const [
              Tab(text: 'صيانة الزبائن'),
              Tab(text: 'جوالات المحل'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tab,
          children: const [
            RepairTicketsTab(),
            StoreBulkTab(),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// تبويب 1: صيانة الزبائن
// =====================================================================
class RepairTicketsTab extends StatefulWidget {
  const RepairTicketsTab({super.key});

  @override
  State<RepairTicketsTab> createState() => _RepairTicketsTabState();
}

class _RepairTicketsTabState extends State<RepairTicketsTab> {
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  final _device = TextEditingController();
  final _issue = TextEditingController();
  final _total = TextEditingController(text: '0');
  final _paid = TextEditingController(text: '0');
  final _search = TextEditingController();

  String _type = 'صيانة هاردوير';
  DateTime? _due;
  int? _partId;

  List<Map<String, Object?>> _parts = [];
  List<Map<String, Object?>> _tickets = [];
  String _statusFilter = 'ALL';
  bool _loading = true;

  static const List<String> _statuses = [
    'قيد الفحص',
    'جاري الإصلاح',
    'جاهز للتسليم',
    'تم التسليم',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _customer.dispose();
    _phone.dispose();
    _device.dispose();
    _issue.dispose();
    _total.dispose();
    _paid.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;

    final parts = await db.query(
      'products',
      where: "is_service=0 AND active=1 AND stock_milli>0",
      orderBy: 'name ASC',
    );

    final q = _search.text.trim();
    List<Map<String, Object?>> tickets;
    if (_statusFilter == 'ALL' && q.isEmpty) {
      tickets = await db.query('repair_tickets', orderBy: 'id DESC');
    } else if (q.isEmpty) {
      tickets = await db.query(
        'repair_tickets',
        where: 'status=?',
        whereArgs: [_statusFilter],
        orderBy: 'id DESC',
      );
    } else if (_statusFilter == 'ALL') {
      tickets = await db.query(
        'repair_tickets',
        where: 'customer_name LIKE ? OR phone LIKE ? OR device LIKE ? OR issue LIKE ?',
        whereArgs: ['%$q%', '%$q%', '%$q%', '%$q%'],
        orderBy: 'id DESC',
      );
    } else {
      tickets = await db.query(
        'repair_tickets',
        where:
            'status=? AND (customer_name LIKE ? OR phone LIKE ? OR device LIKE ? OR issue LIKE ?)',
        whereArgs: [_statusFilter, '%$q%', '%$q%', '%$q%', '%$q%'],
        orderBy: 'id DESC',
      );
    }

    if (!mounted) return;
    final validPartIds = parts.map((p) => p['id']).whereType<int>().toSet();
    setState(() {
      _parts = parts;
      _tickets = tickets;
      if (_partId != null && !validPartIds.contains(_partId)) {
        _partId = null;
      }
      _loading = false;
    });
  }

  Future<void> _addTicket() async {
    final customer = _customer.text.trim();
    final device = _device.text.trim();
    final issue = _issue.text.trim();
    if (customer.isEmpty || device.isEmpty || issue.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال اسم الزبون ونوع الجهاز والعطل')),
      );
      return;
    }

    final totalMinor =
        ((double.tryParse(_total.text.trim().replaceAll(',', '')) ?? 0) * 100)
            .round();
    final paidMinor =
        ((double.tryParse(_paid.text.trim().replaceAll(',', '')) ?? 0) * 100)
            .round();

    final db = await AppDatabase.instance.database;
    try {
      await db.transaction((txn) async {
        String? partName;
        if (_partId != null) {
          final rows = await txn.query(
            'products',
            columns: ['id', 'name', 'stock_milli'],
            where: 'id=?',
            whereArgs: [_partId],
          );
          if (rows.isNotEmpty) {
            final stockMilli = (rows.first['stock_milli'] as int?) ?? 0;
            if (stockMilli < 1000) {
              throw StateError('القطعة المختارة غير متوفرة في المخزون');
            }
            partName = (rows.first['name'] as String?) ?? '';
            await txn.rawUpdate(
              'UPDATE products SET stock_milli = stock_milli - 1000 WHERE id=?',
              [_partId],
            );
          await txn.insert('inventory_movements', {
            'product_id': _partId,
            'source': 'adjustment',
            'qty_delta_milli': -1000,
            'note': 'سحب لتذكرة صيانة ($partName)',
          });
          }
        }

        final code = 'R-${DateTime.now().millisecondsSinceEpoch}';
        await txn.insert('repair_tickets', {
          'ticket_code': code,
          'customer_name': customer,
          'phone': _phone.text.trim(),
          'device': device,
          'service_type': _type,
          'issue': issue,
          'part_id': _partId,
          'part_name': partName,
          'total_minor': totalMinor,
          'paid_minor': paidMinor,
          'status': 'قيد الفحص',
          'due_date': _due?.toIso8601String().substring(0, 10),
          'created_at': DateTime.now().toIso8601String().substring(0, 10),
        });
      });

      _customer.clear();
      _phone.clear();
      _device.clear();
      _issue.clear();
      _total.text = '0';
      _paid.text = '0';
      setState(() {
        _partId = null;
        _due = null;
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل تذكرة الصيانة بنجاح')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر الحفظ: $e')),
      );
    }
  }

  Future<void> _cycleStatus(Map<String, Object?> ticket) async {
    final current = (ticket['status'] as String?) ?? 'قيد الفحص';
    final idx = _statuses.indexOf(current);
    final next = _statuses[(idx + 1) % _statuses.length];
    final db = await AppDatabase.instance.database;
    await db.update(
      'repair_tickets',
      {'status': next},
      where: 'id=?',
      whereArgs: [ticket['id']],
    );
    await _load();
  }

  Future<void> _collect(Map<String, Object?> ticket) async {
    final paid = (ticket['paid_minor'] as int?) ?? 0;
    final left = ((ticket['total_minor'] as int?) ?? 0) - paid;
    var text = amountText(left / 100);
    int? accountId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحصيل دفعة صيانة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            initialValue: text,
            inputFormatters: [ThousandsFormatter()],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'المبلغ'),
            onChanged: (v) => text = v,
          ),
          MoneyAccountPicker(onChanged: (id, _) => accountId = id),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تحصيل')),
        ],
      ),
    );
    if (ok != true) return;
    final value = double.tryParse(text.replaceAll(',', ''));
    final minor = value == null || !value.isFinite ? 0 : (value * 100).round();
    if (minor <= 0 || minor > left) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('المبلغ غير صحيح أو أكبر من المتبقي')));
      }
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.update(
        'repair_tickets', {'paid_minor': paid + minor, 'paid_account_id': accountId},
        where: 'id=? AND paid_minor=?', whereArgs: [ticket['id'], paid]);
    await _load();
  }

  Future<void> _copyWhatsApp(Map<String, Object?> ticket) async {
    final device = (ticket['device'] as String?) ?? '';
    final status = (ticket['status'] as String?) ?? '';
    final msg = 'جهاز $device - الحالة: $status';
    await Clipboard.setData(ClipboardData(text: msg));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم نسخ رسالة واتساب: $msg')),
    );
  }

  Color _statusColor(String status) => switch (status) {
        'قيد الفحص' => _amber,
        'جاري الإصلاح' => _blue,
        'جاهز للتسليم' => _green,
        'تم التسليم' => Colors.white70,
        _ => _gold,
      };

  @override
  Widget build(BuildContext context) {
    final partIds = _parts.map((p) => p['id']).whereType<int>().toSet();
    final safePartId = partIds.contains(_partId) ? _partId : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'تسجيل جهاز صيانة جديد',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _f(_customer, 'اسم الزبون *')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _f(_phone, 'رقم الجوال', kb: TextInputType.phone),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _f(_device, 'نوع الجهاز *')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _type,
                        dropdownColor: _card,
                        style: const TextStyle(color: Colors.white),
                        decoration: _dec('نوع الخدمة'),
                        items: const [
                          DropdownMenuItem(
                            value: 'صيانة هاردوير',
                            child: Text('صيانة هاردوير'),
                          ),
                          DropdownMenuItem(
                            value: 'سوفت وير وبرمجة',
                            child: Text('سوفت وير وبرمجة'),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _type = v ?? 'صيانة هاردوير'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _f(_issue, 'وصف العطل *'),
                const SizedBox(height: 10),
                if (!isCashier.value)
                TextButton.icon(
                  onPressed: () async {
                    await Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const PurchaseInvoiceScreen()));
                    await _load();
                  },
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('القطعة غير متوفرة؟ اشترِها من مورد'),
                ),
                DropdownButtonFormField<int?>(
                  initialValue: safePartId,
                  dropdownColor: _card,
                  style: const TextStyle(color: Colors.white),
                  decoration: _dec('قطعة غيار من المخزون (اختياري)'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('بدون سحب قطعة'),
                    ),
                    ..._parts.where((p) => p['id'] is int).map(
                          (p) => DropdownMenuItem<int?>(
                            value: p['id'] as int,
                            child: Text(
                              '${p['name']} (متوفر: ${(((p['stock_milli'] as int?) ?? 0) / 1000).toStringAsFixed(0)})',
                            ),
                          ),
                        ),
                  ],
                  onChanged: (v) => setState(() => _partId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _f(
                        _total,
                        'الإجمالي',
                        kb: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _f(
                        _paid,
                        'المدفوع',
                        kb: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _due ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _due = picked);
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _card2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _due == null
                          ? 'تاريخ التسليم المتوقع (اختياري)'
                          : 'التسليم: ${_due!.year}/${_due!.month}/${_due!.day}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: _addTicket,
                    child: const Text('حفظ تذكرة الصيانة'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (_) => _load(),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('بحث بالاسم، الجوال، الجهاز، أو العطل...'),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in ['ALL', ..._statuses])
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(f == 'ALL' ? 'الكل' : f),
                      selected: _statusFilter == f,
                      selectedColor: _gold,
                      labelStyle: TextStyle(
                        color: _statusFilter == f ? Colors.black : Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (_) {
                        setState(() => _statusFilter = f);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_tickets.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'لا توجد تذاكر صيانة',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            )
          else
            ..._tickets.map((t) {
              final status = (t['status'] as String?) ?? 'قيد الفحص';
              final total = (((t['total_minor'] as int?) ?? 0) / 100);
              final paid = (((t['paid_minor'] as int?) ?? 0) / 100);
              final partName = t['part_name'] as String?;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${t['device'] ?? ''} • ${t['customer_name'] ?? ''}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _statusColor(status).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: _statusColor(status),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${t['service_type'] ?? ''} • ${t['issue'] ?? ''}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    if (partName != null && partName.isNotEmpty)
                      Text(
                        'قطعة مسحوبة: $partName',
                        style: const TextStyle(color: _gold, fontSize: 12),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'الإجمالي: ${amountText(total, 0)} • المدفوع: ${amountText(paid, 0)} • المتبقي: ${(total - paid).toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (((t['total_minor'] as int?) ?? 0) > ((t['paid_minor'] as int?) ?? 0))
              TextButton.icon(
                onPressed: () => _collect(t),
                icon: const Icon(Icons.payments),
                label: const Text('تحصيل دفعة'),
              ),
            Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _blue,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _cycleStatus(t),
                            child: const Text('تغيير الحالة'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _green,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: () => _copyWhatsApp(t),
                            icon: const Icon(Icons.chat, size: 16),
                            label: const Text('واتساب'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: _card2,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );

  Widget _f(TextEditingController c, String label, {TextInputType? kb}) =>
      TextField(
        controller: c,
      inputFormatters: [if (kb != null && kb != TextInputType.phone) ThousandsFormatter()],
        keyboardType: kb,
        style: const TextStyle(color: Colors.white),
        decoration: _dec(label),
      );
}

// =====================================================================
// تبويب 2: جوالات المحل (صيانة / برمجة دفعات)
// =====================================================================
class StoreBulkTab extends StatefulWidget {
  const StoreBulkTab({super.key});

  @override
  State<StoreBulkTab> createState() => _StoreBulkTabState();
}

class _StoreBulkTabState extends State<StoreBulkTab> {
  final _device = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _cost = TextEditingController(text: '0');
  final _notes = TextEditingController();
  List<Map<String, Object?>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _device.dispose();
    _qty.dispose();
    _cost.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('store_repairs', orderBy: 'id DESC');
    if (!mounted) return;
    setState(() {
      _items = rows;
      _loading = false;
    });
  }

  Future<void> _add() async {
    if (_device.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل اسم الجهاز')),
      );
      return;
    }
    final qty = (int.tryParse(_qty.text.trim()) ?? 1).clamp(1, 100000);
    final costMinor =
        ((double.tryParse(_cost.text.trim().replaceAll(',', '')) ?? 0) * 100)
            .round();

    final db = await AppDatabase.instance.database;
    await db.insert('store_repairs', {
      'device': _device.text.trim(),
      'qty': qty,
      'cost_minor': costMinor,
      'notes': _notes.text.trim(),
      'status': 'قيد العمل',
      'created_at': DateTime.now().toIso8601String().substring(0, 10),
    });

    _device.clear();
    _qty.text = '1';
    _cost.text = '0';
    _notes.clear();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت إضافة سجل جوالات المحل')),
    );
  }

  Future<void> _toggleDone(Map<String, Object?> row) async {
    final current = (row['status'] as String?) ?? 'قيد العمل';
    final next = current == 'مكتمل' ? 'قيد العمل' : 'مكتمل';
    final db = await AppDatabase.instance.database;
    await db.update(
      'store_repairs',
      {'status': next},
      where: 'id=?',
      whereArgs: [row['id']],
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'إضافة صيانة / برمجة جوالات المحل',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _device,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'اسم الجهاز / الدفعة *',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qty,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'العدد',
                          labelStyle: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _cost, inputFormatters: [ThousandsFormatter()],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(color: _red),
                        decoration: const InputDecoration(
                          labelText: 'التكلفة',
                          labelStyle: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notes,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: _add,
                    child: const Text('حفظ'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد سجلات لجوالات المحل',
                style: TextStyle(color: Colors.white70),
              ),
            )
          else
            ..._items.map((r) {
              final status = (r['status'] as String?) ?? 'قيد العمل';
              final done = status == 'مكتمل';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r['device'] ?? ''} (العدد: ${r['qty'] ?? 1})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'التكلفة: ${(((r['cost_minor'] as int?) ?? 0) / 100).toStringAsFixed(0)} ر.ي • $status',
                            style: TextStyle(
                              color: done ? _green : _amber,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: done ? Colors.white24 : _green,
                        foregroundColor: done ? Colors.white : Colors.black,
                      ),
                      onPressed: () => _toggleDone(r),
                      child: Text(done ? 'إعادة فتح' : 'إكمال'),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
