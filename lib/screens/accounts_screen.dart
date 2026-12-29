import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/database/chart_of_accounts.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/database/app_database.dart';
import '../repositories/parties_repository.dart';

const _bg = Color(0xFF0F2A2E);
const _card = Color(0xFF0F2A2E);
const _card2 = Color(0xFF0F2A2E);
const _gold = Color(0xFFF2B544);
const _green = Color(0xFF00D99A);
const _red = Color(0xFFFF2D55);
const _blue = Color(0xFF4FB3D9);

InputDecoration _darkInput({
  String? labelText,
  String? hintText,
  Widget? prefixIcon,
  EdgeInsetsGeometry? contentPadding,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    prefixIcon: prefixIcon,
    contentPadding: contentPadding ??
        const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    labelStyle: const TextStyle(color: Colors.white70),
    hintStyle: const TextStyle(color: Colors.white38),
    filled: true,
    fillColor: _card2,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.white12),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.white12),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _gold, width: 1.5),
    ),
  );
}

class _AccOpt {
  final String key;
  final String group;
  final String name;
  final int balance;
  final String kind;
  final int id;

  const _AccOpt({
    required this.key,
    required this.group,
    required this.name,
    required this.balance,
    required this.kind,
    required this.id,
  });
}

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: Theme.of(context).copyWith(
          canvasColor: _card,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: _card2,
            labelStyle: const TextStyle(color: Colors.white70),
            hintStyle: const TextStyle(color: Colors.white38),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white12),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white12),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _gold, width: 1.5),
            ),
          ),
        ),
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _bg,
            elevation: 0,
            centerTitle: true,
            title: const Text(
              'الحسابات 📖',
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
                Tab(text: 'قيود اليومية'),
                Tab(text: 'دليل الحسابات'),
                Tab(text: 'تقارير وطباعة'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tab,
            children: const [
              LedgerTab(),
              DirectoryTab(),
              ReportsTab(),
            ],
          ),
        ),
      ),
    );
  }
}

Future<List<_AccOpt>> loadAccountOptions() async {
  final db = await AppDatabase.instance.database;
  final repo = PartiesRepository();
  final out = <_AccOpt>[];

  final accs = await db.query('accounts',
      where: "code LIKE 'BANK-%' OR code LIKE 'CASH-%' OR code LIKE 'PETTY%' "
          "OR code LIKE 'WALLET-%' OR code IN (?, ?)",
      whereArgs: [ChartOfAccounts.cashCode, ChartOfAccounts.mainCashCode],
      orderBy: 'name ASC');
  for (final a in accs) {
    final accId = a['id'] as int?;
    if (accId == null) continue;
    final bal = await db.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount_minor ELSE -amount_minor END),0) as b FROM cash_transactions WHERE account_id=?",
      [accId],
    );
    String group = 'صندوق';
    final code = ((a['code'] as String?) ?? '').toUpperCase();
    final rawName = (a['name'] as String?) ?? '';
    final name = rawName.toLowerCase();
    if (code.startsWith('BANK-') ||
        name.contains('بنك') ||
        name.contains('bank')) {
      group = 'بنك';
    } else if (code.startsWith('PETTY') ||
        name.contains('نثريات') ||
        name.contains('نثري')) {
      group = 'نثريات';
    } else if (code.startsWith('WALLET-') ||
        name.contains('محفظة') ||
        name.contains('جيب') ||
        name.contains('ون كاش') ||
        name.contains('فلوسك')) {
      group = 'بنك';
    } else if (name.contains('موظف') || name.contains('فني')) {
      group = 'موظف';
    }
    out.add(
      _AccOpt(
        key: 'custom:$accId',
        group: group,
        name: rawName,
        balance: (bal.first['b'] as int?) ?? 0,
        kind: 'custom',
        id: accId,
      ),
    );
  }

  final customers = await repo.getCustomers();
  for (final c in customers) {
    final id = c.id;
    if (id == null) continue;
    final s = await db.rawQuery(
      "SELECT COALESCE(SUM(total_minor-paid_minor),0) as d FROM sales WHERE party_type='customer' AND party_id=? AND status='posted'",
      [id],
    );
    final v = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_minor),0) as x FROM vouchers WHERE voucher_type='receipt' AND party_type='customer' AND party_id=?",
      [id],
    );
    final j = await db.rawQuery(
      "SELECT COALESCE(SUM(delta_minor),0) as x FROM manual_journal_entries WHERE account_key=?",
      ['cust:$id'],
    );
    out.add(
      _AccOpt(
        key: 'cust:$id',
        group: 'عميل',
        name: c.name,
        balance: c.openingBalanceMinor +
            ((s.first['d'] as int?) ?? 0) -
            ((v.first['x'] as int?) ?? 0) +
            ((j.first['x'] as int?) ?? 0),
        kind: 'cust',
        id: id,
      ),
    );
  }

  final suppliers = await repo.getSuppliers();
  for (final s in suppliers) {
    final id = s.id;
    if (id == null) continue;
    final p = await db.rawQuery(
      "SELECT COALESCE(SUM(total_minor-paid_minor),0) as d FROM purchases WHERE party_type='supplier' AND party_id=? AND status='posted'",
      [id],
    );
    final v = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_minor),0) as x FROM vouchers WHERE voucher_type='payment' AND party_type='supplier' AND party_id=?",
      [id],
    );
    final j = await db.rawQuery(
      "SELECT COALESCE(SUM(delta_minor),0) as x FROM manual_journal_entries WHERE account_key=?",
      ['sup:$id'],
    );
    out.add(
      _AccOpt(
        key: 'sup:$id',
        group: 'تاجر',
        name: s.name,
        balance: s.openingBalanceMinor +
            ((p.first['d'] as int?) ?? 0) -
            ((v.first['x'] as int?) ?? 0) +
            ((j.first['x'] as int?) ?? 0),
        kind: 'sup',
        id: id,
      ),
    );
  }

  final emps = await repo.getEmployees();
  for (final e in emps) {
    final id = e.id;
    if (id == null) continue;
    final j = await db.rawQuery(
      "SELECT COALESCE(SUM(delta_minor),0) as x FROM manual_journal_entries WHERE account_key=?",
      ['emp:$id'],
    );
    final v = await db.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN voucher_type='payment' THEN amount_minor ELSE -amount_minor END),0) as x FROM vouchers WHERE party_type='employee' AND party_id=?",
      [id],
    );
    out.add(
      _AccOpt(
        key: 'emp:$id',
        group: 'موظف',
        name: e.name,
        balance: e.openingBalanceMinor +
            ((j.first['x'] as int?) ?? 0) +
            ((v.first['x'] as int?) ?? 0),
        kind: 'emp',
        id: id,
      ),
    );
  }

  return out;
}

class LedgerTab extends StatefulWidget {
  const LedgerTab({super.key});

  @override
  State<LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends State<LedgerTab> {
  List<_AccOpt> _opts = [];
  String? _key;
  String _type = 'in';
  DateTime _date = DateTime.now();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  final _search = TextEditingController();
  List<Map<String, Object?>> _entries = [];
  Map<String, int> _summary = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final opts = await loadAccountOptions();
    final db = await AppDatabase.instance.database;
    final q = _search.text.trim();
    List<Map<String, Object?>> entries;
    if (q.isEmpty) {
      entries = await db.query(
        'manual_journal_entries',
        orderBy: 'id DESC',
        limit: 200,
      );
    } else {
      entries = await db.query(
        'manual_journal_entries',
        where: 'description LIKE ? OR account_name LIKE ? OR account_group LIKE ?',
        whereArgs: ['%$q%', '%$q%', '%$q%'],
        orderBy: 'id DESC',
        limit: 200,
      );
    }

    int daily = 0, mainBox = 0, banks = 0, petty = 0, cust = 0, sup = 0;
    for (final o in opts) {
      if (o.name == 'صندوق اليومية') daily = o.balance;
      if (o.name == 'الصندوق الرئيسي') mainBox = o.balance;
      if (o.group == 'بنك') banks += o.balance;
      if (o.group == 'نثريات') petty += o.balance;
      if (o.group == 'عميل') cust += o.balance;
      if (o.group == 'تاجر') sup += o.balance;
    }

    if (!mounted) return;
    setState(() {
      _opts = opts;
      _summary = {
        'daily': daily,
        'main': mainBox,
        'banks': banks,
        'petty': petty,
        'cust': cust,
        'sup': sup,
      };
      _entries = entries;
      if (_key == null && opts.isNotEmpty) _key = opts.first.key;
      if (_key != null && !opts.any((o) => o.key == _key)) {
        _key = opts.isNotEmpty ? opts.first.key : null;
      }
    });
  }

  Future<void> _add() async {
    final amount =
        ((double.tryParse(_amount.text.trim().replaceAll(',', '')) ?? 0) *
                100)
            .round();
    if (_key == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر الحساب أولاً')),
      );
      return;
    }
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ادخل مبلغ أكبر من صفر')),
      );
      return;
    }
    if (_desc.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب البيان / الوصف')),
      );
      return;
    }

    final opt = _opts.firstWhere((o) => o.key == _key);
    final delta = _type == 'in' ? amount : -amount;
    final db = await AppDatabase.instance.database;

    await db.transaction((txn) async {
      await txn.insert('manual_journal_entries', {
        'account_key': _key,
        'account_name': opt.name,
        'account_group': opt.group,
        'entry_type': _type,
        'amount_minor': amount,
        'delta_minor': delta,
        'description': _desc.text.trim(),
        'entry_date': _date.toIso8601String().substring(0, 10),
      });
      if (opt.kind == 'custom') {
        await txn.insert('cash_transactions', {
          'direction': _type == 'in' ? 'in' : 'out',
          'payment_method': 'cash',
          'amount_minor': amount,
          'account_id': opt.id,
          'description': _desc.text.trim(),
        });
      }
    });

    _amount.clear();
    _desc.clear();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم ترحيل قيد اليومية')),
      );
    }
  }

  Future<void> _deleteEntry(Map<String, Object?> je) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text(
            'حذف القيد؟',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'هل تريد حذف قيد ${je['description'] ?? ''}؟\nسيتم عكس تأثيره على الرصيد.',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('إلغاء', style: TextStyle(color: _gold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _red),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete(
        'manual_journal_entries',
        where: 'id=?',
        whereArgs: [je['id']],
      );
      final key = (je['account_key'] as String?) ?? '';
      if (key.startsWith('custom:')) {
        final parts = key.split(':');
        final accId = parts.length > 1 ? int.tryParse(parts[1]) : null;
        if (accId != null) {
          await txn.delete(
            'cash_transactions',
            where: 'account_id=? AND amount_minor=? AND description=?',
            whereArgs: [accId, je['amount_minor'], je['description']],
          );
        }
      }
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final validKeys = _opts.map((o) => o.key).toSet();
    final safeKey = validKeys.contains(_key) ? _key : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.2,
            children: [
              _sum('صندوق اليومية', _summary['daily'] ?? 0, _green),
              _sum('الصندوق الرئيسي', _summary['main'] ?? 0, _gold),
              _sum('البنوك', _summary['banks'] ?? 0, _blue),
              _sum('نثريات المحل', _summary['petty'] ?? 0, _red),
              _sum('العملاء', _summary['cust'] ?? 0, Colors.white),
              _sum('التجار / الموردون', _summary['sup'] ?? 0, _gold),
            ],
          ),
          const SizedBox(height: 14),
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
                    'إضافة قيد يومية / حركة مالية',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: safeKey,
                  isExpanded: true,
                  dropdownColor: _card,
                  iconEnabledColor: _gold,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: _darkInput(labelText: 'الحساب'),
                  items: _opts
                      .map(
                        (o) => DropdownMenuItem(
                          value: o.key,
                          child: Text(
                            '[${o.group}] ${o.name} (${amountText((o.balance / 100), 0)})',
                            style: const TextStyle(color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _key = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _type,
                        isExpanded: true,
                        dropdownColor: _card,
                        iconEnabledColor: _gold,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: _darkInput(labelText: 'نوع القيد'),
                        items: const [
                          DropdownMenuItem(
                            value: 'in',
                            child: Text('وارد / مدين (+)', style: TextStyle(color: Colors.white)),
                          ),
                          DropdownMenuItem(
                            value: 'out',
                            child: Text('منصرف / دائن (-)', style: TextStyle(color: Colors.white)),
                          ),
                        ],
                        onChanged: (v) => setState(() => _type = v ?? 'in'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (p != null) setState(() => _date = p);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _card2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today,
                                color: _gold,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_date.year}/${_date.month}/${_date.day}',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _amount, inputFormatters: [ThousandsFormatter()],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: _green, fontWeight: FontWeight.bold),
                  decoration: _darkInput(labelText: 'المبلغ'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _desc,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput(
                    labelText: 'البيان / الوصف',
                    hintText: 'مثال: سحب نثريات، راتب موظف، إيداع بنك...',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _add,
                    child: const Text(
                      'ترحيل القيد',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                'سجل قيود اليومية',
                style: TextStyle(
                  color: _green,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => _load(),
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput(
                    hintText: 'بحث في البيان أو اسم الحساب...',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...(_entries.isEmpty
              ? [
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'لا توجد قيود يومية مسجلة بعد',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ]
              : _entries.map((je) {
                  final isIn = je['entry_type'] == 'in';
                  final amt = (((je['amount_minor'] as int?) ?? 0) / 100);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${je['account_name'] ?? ''} (${je['account_group'] ?? ''})',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${je['description'] ?? ''} • ${je['entry_date'] ?? ''}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${isIn ? '+' : '-'}${amountText(amt, 0)}',
                          style: TextStyle(
                            color: isIn ? _green : _red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.white54,
                            size: 20,
                          ),
                          onPressed: () => _deleteEntry(je),
                        ),
                      ],
                    ),
                  );
                })),
        ],
      ),
    );
  }

  Widget _sum(String label, int bal, Color c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              amountText((bal / 100), 0),
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
      );
}

class DirectoryTab extends StatefulWidget {
  const DirectoryTab({super.key});

  @override
  State<DirectoryTab> createState() => _DirectoryTabState();
}

class _DirectoryTabState extends State<DirectoryTab> {
  String _group = 'بنك';
  String _filter = 'ALL';
  final _name = TextEditingController();
  final _info = TextEditingController();
  final _opening = TextEditingController(text: '0');
  List<_AccOpt> _all = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _info.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final o = await loadAccountOptions();
    if (mounted) setState(() => _all = o);
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final opening =
        ((double.tryParse(_opening.text.trim().replaceAll(',', '')) ?? 0) *
                100)
            .round();
    final repo = PartiesRepository();
    final db = await AppDatabase.instance.database;

    if (_group == 'عميل') {
      await repo.addCustomer(
        name: name,
        phone: _info.text.trim(),
        openingBalanceMinor: opening,
      );
    } else if (_group == 'تاجر') {
      await repo.addSupplier(
        name: name,
        phone: _info.text.trim(),
        openingBalanceMinor: opening,
      );
    } else if (_group == 'موظف') {
      await repo.addEmployee(
        name: name,
        phone: _info.text.trim(),
        openingBalanceMinor: opening,
      );
    } else {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final code = _group == 'بنك'
          ? 'BANK-$ts'
          : _group == 'نثريات'
              ? 'PETTY-$ts'
              : 'CASH-$ts';
      final id = await db.insert('accounts', {
        'code': code,
        'name': _info.text.trim().isEmpty ? name : '$name - ${_info.text.trim()}',
        'account_type': 'asset',
      });
      if (opening > 0) {
        await db.insert('cash_transactions', {
          'direction': 'in',
          'payment_method': 'cash',
          'amount_minor': opening,
          'account_id': id,
          'description': 'رصيد افتتاحي',
        });
        await db.insert('manual_journal_entries', {
          'account_key': 'custom:$id',
          'account_name': name,
          'account_group': _group,
          'entry_type': 'in',
          'amount_minor': opening,
          'delta_minor': opening,
          'description': 'رصيد افتتاحي',
          'entry_date': DateTime.now().toIso8601String().substring(0, 10),
        });
      }
    }

    _name.clear();
    _info.clear();
    _opening.text = '0';
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إضافة الحساب بنجاح')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final list =
        _all.where((o) => _filter == 'ALL' || o.group == _filter).toList();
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
                    'إضافة حساب جديد',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _group,
                  isExpanded: true,
                  dropdownColor: _card,
                  iconEnabledColor: _gold,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: _darkInput(labelText: 'المجموعة'),
                  items: const [
                    DropdownMenuItem(value: 'بنك', child: Text('بنك', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 'موظف', child: Text('موظف', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 'نثريات', child: Text('نثريات المحل', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 'صندوق', child: Text('صندوق', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 'عميل', child: Text('عميل', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 'تاجر', child: Text('تاجر / مورد', style: TextStyle(color: Colors.white))),
                  ],
                  onChanged: (v) => setState(() => _group = v ?? 'بنك'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _name,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput(labelText: 'اسم الحساب *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _info,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput(
                    labelText: 'رقم الحساب أو الجوال (اختياري)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _opening, inputFormatters: [ThousandsFormatter()],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: _green, fontWeight: FontWeight.bold),
                  decoration: _darkInput(labelText: 'رصيد افتتاحي'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _add,
                    child: const Text(
                      'حفظ الحساب',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in [
                'ALL',
                'صندوق',
                'بنك',
                'عميل',
                'تاجر',
                'موظف',
                'نثريات',
              ])
                ChoiceChip(
                  label: Text(
                    f == 'ALL'
                        ? 'الكل'
                        : f == 'تاجر'
                            ? 'التجار'
                            : f == 'صندوق'
                                ? 'الصناديق'
                                : f == 'بنك'
                                    ? 'البنوك'
                                    : f == 'عميل'
                                        ? 'العملاء'
                                        : f == 'موظف'
                                            ? 'الموظفون'
                                            : 'النثريات',
                  ),
                  selected: _filter == f,
                  selectedColor: _gold,
                  backgroundColor: _card,
                  labelStyle: TextStyle(
                    color: _filter == f ? Colors.black : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ...list.map(
            (o) => Container(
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _gold.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            o.group,
                            style: const TextStyle(
                              color: _gold,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          o.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${amountText((o.balance / 100), 0)} ر.ي',
                    style: TextStyle(
                      color: o.balance >= 0 ? _green : _red,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  List<_AccOpt> _opts = [];
  String? _selectedKey;
  DateTime _fromDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _toDate = DateTime.now();
  List<Map<String, Object?>> _statement = [];
  bool _loading = false;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final opts = await loadAccountOptions();
    if (!mounted) return;
    setState(() {
      _opts = opts;
      _selectedKey = opts.isNotEmpty ? opts.first.key : null;
    });
    await _loadStatement();
  }

  Future<void> _loadStatement() async {
    if (_selectedKey == null) return;
    setState(() => _loading = true);
    final db = await AppDatabase.instance.database;
    final fromStr = _fromDate.toIso8601String().substring(0, 10);
    final toStr = _toDate.toIso8601String().substring(0, 10);
    final rows = await db.query(
      'manual_journal_entries',
      where: 'account_key = ? AND entry_date >= ? AND entry_date <= ?',
      whereArgs: [_selectedKey, fromStr, toStr],
      orderBy: 'entry_date ASC, id ASC',
    );
    if (!mounted) return;
    setState(() {
      _statement = rows;
      _loading = false;
    });
  }

  _AccOpt _currentOpt() {
    return _opts.firstWhere(
      (o) => o.key == _selectedKey,
      orElse: () => const _AccOpt(
        key: '',
        group: '',
        name: 'حساب',
        balance: 0,
        kind: '',
        id: 0,
      ),
    );
  }

  Future<void> _printPdf() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final opt = _currentOpt();
      final fromStr = _fromDate.toIso8601String().substring(0, 10);
      final toStr = _toDate.toIso8601String().substring(0, 10);
      final totalDelta = _statement.fold<int>(
        0,
        (sum, r) => sum + ((r['delta_minor'] as int?) ?? 0),
      );

      final arabicFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
      final arabicBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
      final doc = pw.Document(
        theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicBold),
      );
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          build: (context) => [
            pw.Header(
              level: 0,
              child: pw.Text(
                'كشف حساب: ${opt.name} (${opt.group})',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Text('الفترة: من $fromStr إلى $toStr'),
            pw.Text(
              'الرصيد الحالي: ${amountText((opt.balance / 100), 2)} ر.ي',
            ),
            pw.Text(
              'صافي حركة الفترة: ${amountText((totalDelta / 100), 2)} ر.ي',
            ),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: const ['التاريخ', 'البيان', 'النوع', 'المبلغ'],
              data: _statement.map((r) {
                final isIn = r['entry_type'] == 'in';
                final amt = ((r['amount_minor'] as int?) ?? 0) / 100;
                return [
                  '${r['entry_date'] ?? ''}',
                  '${r['description'] ?? ''}',
                  isIn ? 'وارد (+)' : 'منصرف (-)',
                  '${isIn ? '+' : '-'}${amountText(amt, 2)}',
                ];
              }).toList(),
            ),
          ],
        ),
      );

      await Printing.layoutPdf(
        onLayout: (format) async => doc.save(),
        name: 'statement_${opt.name}_$fromStr.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت الطباعة: $e')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _copyStatement() async {
    final opt = _currentOpt();
    final buf = StringBuffer()
      ..writeln('كشف حساب: ${opt.name} (${opt.group})')
      ..writeln(
        'الفترة: ${_fromDate.toIso8601String().substring(0, 10)} إلى ${_toDate.toIso8601String().substring(0, 10)}',
      )
      ..writeln('الرصيد الحالي: ${amountText((opt.balance / 100), 2)} ر.ي')
      ..writeln('----------------------------------------');
    for (final r in _statement) {
      final isIn = r['entry_type'] == 'in';
      final amt = ((r['amount_minor'] as int?) ?? 0) / 100;
      buf.writeln(
        '${r['entry_date']} | ${isIn ? '+' : '-'}${amountText(amt, 2)} | ${r['description'] ?? ''}',
      );
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ كشف الحساب للطباعة أو المشاركة')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final validKeys = _opts.map((o) => o.key).toSet();
    final safeKey = validKeys.contains(_selectedKey) ? _selectedKey : null;
    final totalDelta = _statement.fold<int>(
      0,
      (sum, r) => sum + ((r['delta_minor'] as int?) ?? 0),
    );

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
                DropdownButtonFormField<String>(
                  initialValue: safeKey,
                  isExpanded: true,
                  dropdownColor: _card,
                  iconEnabledColor: _gold,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: _darkInput(labelText: 'اختر الحساب'),
                  items: _opts
                      .map(
                        (o) => DropdownMenuItem(
                          value: o.key,
                          child: Text(
                            '[${o.group}] ${o.name}',
                            style: const TextStyle(color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    setState(() => _selectedKey = v);
                    _loadStatement();
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: _fromDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (p != null) {
                            setState(() => _fromDate = p);
                            _loadStatement();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _card2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            'من: ${_fromDate.toIso8601String().substring(0, 10)}',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: _toDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (p != null) {
                            setState(() => _toDate = p);
                            _loadStatement();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _card2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            'إلى: ${_toDate.toIso8601String().substring(0, 10)}',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _loadStatement,
                        icon: const Icon(Icons.search),
                        label: const Text('عرض الكشف'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _printing ? null : _printPdf,
                        icon: const Icon(Icons.picture_as_pdf),
                        label: Text(_printing ? 'جاري...' : 'طباعة PDF'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _blue,
                      side: const BorderSide(color: _blue),
                    ),
                    onPressed: _copyStatement,
                    icon: const Icon(Icons.copy),
                    label: const Text('نسخ نص الكشف'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'صافي حركة الفترة',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${amountText((totalDelta / 100), 2)} ر.ي',
                  style: TextStyle(
                    color: totalDelta >= 0 ? _green : _red,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_statement.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'لا توجد حركات في هذه الفترة',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            )
          else
            ..._statement.map((r) {
              final isIn = r['entry_type'] == 'in';
              final amt = ((r['amount_minor'] as int?) ?? 0) / 100;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (r['description'] as String?) ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${r['entry_date'] ?? ''}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${isIn ? '+' : '-'}${amountText(amt, 0)}',
                      style: TextStyle(
                        color: isIn ? _green : _red,
                        fontWeight: FontWeight.bold,
                      ),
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
