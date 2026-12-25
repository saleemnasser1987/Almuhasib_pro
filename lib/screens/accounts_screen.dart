import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../repositories/parties_repository.dart';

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
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الحسابات'),
          centerTitle: true,
          bottom: TabBar(
            controller: _tab,
            tabs: const [
              Tab(icon: Icon(Icons.account_balance), text: 'الحسابات'),
              Tab(icon: Icon(Icons.receipt_long), text: 'السندات'),
              Tab(icon: Icon(Icons.bar_chart), text: 'التقارير'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tab,
          children: const [
            _AccountsTab(),
            _VouchersTab(),
            _ReportsTab(),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// تبويب 1: الحسابات - بنك / صندوق / مصروفات / نثريات
// الرصيد = مجموع القبض - مجموع الصرف من cash_transactions لنفس account_id
// ============================================================
class _AccountsTab extends StatefulWidget {
  const _AccountsTab();

  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  List<Map<String, Object?>> _accounts = [];
  bool _loading = true;
  String _filter = 'الكل'; // الكل | بنك | صندوق | مصروفات | نثريات

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT a.*,
        COALESCE((
          SELECT SUM(CASE WHEN ct.direction = 'in' THEN ct.amount_minor ELSE -ct.amount_minor END)
          FROM cash_transactions ct
          WHERE ct.account_id = a.id
        ), 0) as balance_minor
      FROM accounts a
      ORDER BY a.name ASC
    ''');
    if (mounted) {
      setState(() {
        _accounts = rows;
        _loading = false;
      });
    }
  }

  List<Map<String, Object?>> get _filtered {
    if (_filter == 'الكل') return _accounts;
    return _accounts.where((a) {
      final name = ((a['name'] as String?) ?? '').toLowerCase();
      final code = ((a['code'] as String?) ?? '').toLowerCase();
      final type = (a['account_type'] as String?) ?? '';
      if (_filter == 'بنك') return code.contains('bank') || name.contains('بنك');
      if (_filter == 'صندوق') {
        return code.contains('cash') ||
            name.contains('صندوق') ||
            name.contains('خزنة') ||
            code == '1010';
      }
      if (_filter == 'مصروفات') return type == 'expense' && !name.contains('نثري');
      if (_filter == 'نثريات') return name.contains('نثري');
      return true;
    }).toList();
  }

  Future<void> _addAccount() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddAccountDialog(),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['الكل', 'بنك', 'صندوق', 'مصروفات', 'نثريات']
                  .map(
                    (f) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(f),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _filtered.isEmpty
                  ? const Center(child: Text('لا توجد حسابات، أضف حساباً جديداً'))
                  : ListView.builder(
                      itemCount: _filtered.length,
                      itemBuilder: (_, i) {
                        final a = _filtered[i];
                        final balance = (a['balance_minor'] as int? ?? 0);
                        final type = (a['account_type'] as String?) ?? 'asset';
                        final isExpense = type == 'expense';
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Icon(
                                isExpense
                                    ? Icons.money_off
                                    : Icons.account_balance_wallet,
                              ),
                            ),
                            title: Text(
                              (a['name'] as String?) ?? '',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'الرمز: ${(a['code'] as String?) ?? ''}  •  النوع: ${_typeLabel(type)}\n'
                              'الرصيد: ${(balance / 100).toStringAsFixed(2)} ر.ي',
                            ),
                            isThreeLine: true,
                          ),
                        );
                      },
                    ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _addAccount,
              icon: const Icon(Icons.add),
              label: const Text('+ حساب جديد'),
            ),
          ),
        ),
      ],
    );
  }

  String _typeLabel(String t) => switch (t) {
        'asset' => 'أصول (بنك / صندوق)',
        'liability' => 'التزام',
        'equity' => 'حقوق ملكية',
        'income' => 'إيراد',
        'expense' => 'مصروف',
        _ => t,
      };
}

class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog();

  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  String _kind = 'بنك'; // بنك | صندوق | مصروفات | نثريات
  bool _saving = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_codeCtrl.text.trim().isEmpty || _nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ادخل الرمز والاسم')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final db = await AppDatabase.instance.database;
      await db.insert('accounts', {
        'code': _codeCtrl.text.trim(),
        'name': _nameCtrl.text.trim(),
        'account_type': (_kind == 'بنك' || _kind == 'صندوق') ? 'asset' : 'expense',
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e - الرمز مكرر؟')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('حساب جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'نوع الحساب'),
              items: ['بنك', 'صندوق', 'مصروفات', 'نثريات']
                  .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _kind = v;
                  if (_kind == 'بنك') _codeCtrl.text = 'BANK-';
                  if (_kind == 'صندوق') _codeCtrl.text = 'CASH-';
                  if (_kind == 'مصروفات') _codeCtrl.text = 'EXP-';
                  if (_kind == 'نثريات') _codeCtrl.text = 'PETTY-';
                });
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _codeCtrl,
              decoration: const InputDecoration(
                labelText: 'رمز الحساب',
                hintText: 'مثال: BANK-001',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'اسم الحساب',
                hintText: 'مثال: بنك الكريمي - أو - صندوق المحل',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'جاري...' : 'حفظ'),
        ),
      ],
    );
  }
}

// ============================================================
// تبويب 2: السندات - سند قبض / سند صرف
// البنك / الصندوق إجباري في الاثنين
// قبض = in يزيد الرصيد، صرف = out ينقص الرصيد
// ============================================================
class _VouchersTab extends StatefulWidget {
  const _VouchersTab();

  @override
  State<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends State<_VouchersTab> {
  List<Map<String, Object?>> _vouchers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT v.*,
        CASE v.party_type
          WHEN 'customer' THEN (SELECT name FROM customers WHERE id = v.party_id)
          WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id = v.party_id)
          WHEN 'employee' THEN (SELECT name FROM employees WHERE id = v.party_id)
        END as party_name,
        (SELECT name FROM accounts WHERE id = v.account_id) as account_name
      FROM vouchers v ORDER BY v.id DESC LIMIT 200
    ''');
    if (mounted) {
      setState(() {
        _vouchers = rows;
        _loading = false;
      });
    }
  }

  Future<void> _openVoucher(String type) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _VoucherDialog(voucherType: type),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openVoucher('receipt'),
                  icon: const Icon(Icons.download),
                  label: const Text('سند قبض'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openVoucher('payment'),
                  icon: const Icon(Icons.upload),
                  label: const Text('سند صرف'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _vouchers.isEmpty
                  ? const Center(child: Text('لا توجد سندات'))
                  : ListView.builder(
                      itemCount: _vouchers.length,
                      itemBuilder: (_, i) {
                        final v = _vouchers[i];
                        final isReceipt = v['voucher_type'] == 'receipt';
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: isReceipt
                                  ? Colors.green.shade100
                                  : Colors.red.shade100,
                              child: Icon(
                                isReceipt ? Icons.download : Icons.upload,
                                color: isReceipt ? Colors.green : Colors.red,
                              ),
                            ),
                            title: Text(
                              '${(v['voucher_number'] as String?) ?? ''}  •  ${(v['party_name'] as String?) ?? 'بدون طرف'}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${(v['description'] as String?) ?? ''}\n${(v['account_name'] as String?) ?? 'بدون بنك / صندوق'}  •  ${(v['created_at'] as String?) ?? ''}',
                            ),
                            isThreeLine: true,
                            trailing: Text(
                              '${(((v['amount_minor'] as int?) ?? 0) / 100).toStringAsFixed(2)} ر.ي',
                              style: TextStyle(
                                color: isReceipt ? Colors.green : Colors.red,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _VoucherDialog extends StatefulWidget {
  final String voucherType; // receipt | payment
  const _VoucherDialog({required this.voucherType});

  @override
  State<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends State<_VoucherDialog> {
  final _repo = PartiesRepository();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _partyType = 'customer';
  List<PartyRecord> _parties = [];
  int? _partyId;
  String _paymentMethod = 'cash';
  int? _accountId;
  List<Map<String, Object?>> _accounts = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadParties();
    _loadAccounts();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadParties() async {
    final list = switch (_partyType) {
      'supplier' => await _repo.getSuppliers(),
      'employee' => await _repo.getEmployees(),
      _ => await _repo.getCustomers(),
    };
    if (mounted) {
      setState(() {
        _parties = list;
        _partyId = null;
      });
    }
  }

  Future<void> _loadAccounts() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'accounts',
      where: "account_type = 'asset'",
      orderBy: 'name ASC',
    );
    if (mounted) setState(() => _accounts = rows);
  }

  Future<void> _save() async {
    final amount =
        ((double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0) *
                100)
            .round();

    if (_partyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر الطرف أولاً: عميل / مورد / موظف')),
      );
      return;
    }
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ لازم تختار البنك أو الصندوق، لا يمكن حفظ السند بدونه'),
        ),
      );
      return;
    }
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ادخل مبلغ أكبر من صفر')),
      );
      return;
    }

    if (widget.voucherType == 'payment') {
      final dbCheck = await AppDatabase.instance.database;
      final balRows = await dbCheck.rawQuery(
        "SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount_minor ELSE -amount_minor END), 0) as bal "
        "FROM cash_transactions WHERE account_id = ?",
        [_accountId],
      );
      final balance = (balRows.first['bal'] as int? ?? 0);
      if (amount > balance) {
        if (!mounted) return;
        final proceed = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('الرصيد لا يكفي'),
            content: Text(
              'رصيد هذا الحساب: ${(balance / 100).toStringAsFixed(2)} ر.ي\n'
              'المبلغ المطلوب صرفه: ${(amount / 100).toStringAsFixed(2)} ر.ي\n'
              'هل تريد المتابعة رغم ذلك؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('متابعة'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }

    setState(() => _saving = true);
    try {
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final prefix = widget.voucherType == 'receipt' ? 'R' : 'P';
        final count = await txn.rawQuery(
          'SELECT COUNT(*) as c FROM vouchers WHERE voucher_type = ?',
          [widget.voucherType],
        );
        final n = ((count.first['c'] as int?) ?? 0) + 1;
        final voucherNumber = '$prefix-$n';

        await txn.insert('vouchers', {
          'voucher_number': voucherNumber,
          'voucher_type': widget.voucherType,
          'party_type': _partyType,
          'party_id': _partyId,
          'payment_method': _paymentMethod,
          'amount_minor': amount,
          'account_id': _accountId,
          'description':
              _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        });

        await txn.insert('cash_transactions', {
          'direction': widget.voucherType == 'receipt' ? 'in' : 'out',
          'payment_method': _paymentMethod,
          'amount_minor': amount,
          'account_id': _accountId,
          'description': _descCtrl.text.trim().isEmpty
              ? voucherNumber
              : _descCtrl.text.trim(),
        });
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isReceipt = widget.voucherType == 'receipt';
    final partyIds = _parties.map((p) => p.id).whereType<int>().toSet();
    final safePartyId = partyIds.contains(_partyId) ? _partyId : null;
    final accountIds = _accounts.map((a) => a['id']).whereType<int>().toSet();
    final safeAccountId = accountIds.contains(_accountId) ? _accountId : null;

    return AlertDialog(
      title: Text(isReceipt ? 'سند قبض جديد' : 'سند صرف جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _partyType,
              decoration: const InputDecoration(labelText: 'نوع الطرف'),
              items: const [
                DropdownMenuItem(value: 'customer', child: Text('عميل')),
                DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                DropdownMenuItem(value: 'employee', child: Text('موظف')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _partyType = v);
                _loadParties();
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: safePartyId,
              decoration: const InputDecoration(labelText: 'الطرف'),
              items: _parties
                  .where((p) => p.id != null)
                  .map((p) => DropdownMenuItem<int?>(value: p.id, child: Text(p.name)))
                  .toList(),
              onChanged: (v) => setState(() => _partyId = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: safeAccountId,
              decoration: const InputDecoration(
                labelText: 'البنك / الصندوق * إجباري',
                hintText: 'اختر من أين استلمت / صرفت',
              ),
              items: _accounts
                  .where((a) => a['id'] is int)
                  .map(
                    (a) => DropdownMenuItem<int?>(
                      value: a['id'] as int,
                      child: Text((a['name'] as String?) ?? ''),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _accountId = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                DropdownMenuItem(value: 'bank', child: Text('بنكي')),
              ],
              onChanged: (v) => setState(() => _paymentMethod = v ?? 'cash'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ (ر.ي)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(labelText: 'البيان / ملاحظات'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'جاري...' : 'حفظ'),
        ),
      ],
    );
  }
}

// ============================================================
// تبويب 3: التقارير - ملخص أرصدة البنوك والصناديق والحركة النقدية
// ============================================================
class _ReportsTab extends StatefulWidget {
  const _ReportsTab();

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  bool _loading = true;
  int _totalInMinor = 0;
  int _totalOutMinor = 0;
  List<Map<String, Object?>> _assetBalances = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final sums = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN direction = 'in' THEN amount_minor ELSE 0 END), 0) AS total_in,
        COALESCE(SUM(CASE WHEN direction = 'out' THEN amount_minor ELSE 0 END), 0) AS total_out
      FROM cash_transactions
    ''');
    final assets = await db.rawQuery('''
      SELECT a.id, a.code, a.name,
        COALESCE((
          SELECT SUM(CASE WHEN ct.direction = 'in' THEN ct.amount_minor ELSE -ct.amount_minor END)
          FROM cash_transactions ct
          WHERE ct.account_id = a.id
        ), 0) AS balance_minor
      FROM accounts a
      WHERE a.account_type = 'asset'
      ORDER BY a.name ASC
    ''');
    if (!mounted) return;
    setState(() {
      _totalInMinor = (sums.first['total_in'] as int?) ?? 0;
      _totalOutMinor = (sums.first['total_out'] as int?) ?? 0;
      _assetBalances = assets;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final netMinor = _totalInMinor - _totalOutMinor;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: ListTile(
              title: const Text('إجمالي المقبوضات (IN)'),
              trailing: Text(
                '${(_totalInMinor / 100).toStringAsFixed(2)} ر.ي',
                style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('إجمالي المصروفات (OUT)'),
              trailing: Text(
                '${(_totalOutMinor / 100).toStringAsFixed(2)} ر.ي',
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('صافي الحركة النقدية'),
              trailing: Text(
                '${(netMinor / 100).toStringAsFixed(2)} ر.ي',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'أرصدة البنوك والصناديق',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          if (_assetBalances.isEmpty)
            const Card(
              child: ListTile(title: Text('لا توجد حسابات أصول مسجلة')),
            )
          else
            ..._assetBalances.map(
              (a) => Card(
                child: ListTile(
                  title: Text((a['name'] as String?) ?? ''),
                  subtitle: Text('الرمز: ${(a['code'] as String?) ?? ''}'),
                  trailing: Text(
                    '${(((a['balance_minor'] as int?) ?? 0) / 100).toStringAsFixed(2)} ر.ي',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
