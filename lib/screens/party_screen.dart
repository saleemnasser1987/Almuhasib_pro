import '../utils/amounts.dart';
import 'package:flutter/material.dart';
import '../repositories/parties_repository.dart';
import '../repositories/reports_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class PartyScreen extends StatefulWidget {
  final PartyType partyType;
  final String title;

  const PartyScreen({
    super.key,
    required this.partyType,
    required this.title,
  });

  @override
  State<PartyScreen> createState() => _PartyScreenState();
}

class _PartyScreenState extends State<PartyScreen> {
  final _partiesRepo = PartiesRepository();
  final _reportsRepo = ReportsRepository();

  bool _loading = true;
  String? _error;
  bool _includeInactive = false;
  String _search = '';
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final parties = await _partiesRepo.getByType(
        widget.partyType,
        includeInactive: _includeInactive,
        search: _search,
      );
      final balances = await _reportsRepo.getPartyBalances(widget.partyType.dbValue);
      final balanceMap = <int, int>{
        for (final row in balances)
          if (row.partyId != 0) row.partyId: row.balanceMinor,
      };

      final rows = <Map<String, dynamic>>[];
      for (final p in parties) {
        final id = p.id;
        final bal = id != null
            ? (balanceMap[id] ?? await _partiesRepo.getBalance(widget.partyType, id))
            : 0;
        rows.add({
          'record': p,
          'balance_minor': bal,
        });
      }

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

  Future<void> _showPartyDialog({PartyRecord? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final openingCtrl = TextEditingController(
      text: existing == null
          ? '0'
          : (existing.openingBalanceMinor / 100).toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(existing == null ? 'إضافة ${widget.title}' : 'تعديل ${existing.name}'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(hintText: 'الاسم الكامل'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(hintText: 'رقم الهاتف'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: addressCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(hintText: 'العنوان'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: openingCtrl, inputFormatters: [ThousandsFormatter()],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'الرصيد الافتتاحي',
                    helperText: widget.partyType == PartyType.supplier
                        ? 'مبلغ للمورد عليك (دائن)'
                        : 'مبلغ لك عليه (مدين)'),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    try {
                      AppFormatters.parseMoneyToMinor(v);
                      return null;
                    } catch (_) {
                      return 'صيغة الرصيد غير صالحة';
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final openingMinor = openingCtrl.text.trim().isEmpty
                  ? 0
                  : AppFormatters.parseMoneyToMinor(openingCtrl.text);
              try {
                if (existing == null) {
                  await _partiesRepo.add(
                    widget.partyType,
                    name: nameCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    address: addressCtrl.text.trim(),
                    openingBalanceMinor: openingMinor,
                  );
                } else {
                  await _partiesRepo.updateDetails(
                    widget.partyType,
                    existing.copyWith(
                      name: nameCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      address: addressCtrl.text.trim(),
                      openingBalanceMinor: openingMinor,
                    ),
                  );
                }
                if (!ctx.mounted) return;
                Navigator.pop(ctx, true);
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('تعذر الحفظ: $e')),
                );
              }
            },
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      addressCtrl.dispose();
      openingCtrl.dispose();
    });

    if (saved == true) {
      await _load();
    }
  }

  Future<void> _toggleActive(PartyRecord record) async {
    if (record.id == null) return;
    try {
      await _partiesRepo.setActive(widget.partyType, record.id!, !record.isActive);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث الحالة: $e')),
      );
    }
  }

  Future<void> _confirmAndDelete(PartyRecord record, int balanceMinor) async {
    if (record.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('تأكيد الحذف'),
        content: Text(
          'هل أنت متأكد من حذف "${record.name}"؟\n'
          'الرصيد الحالي: ${AppFormatters.formatMoneyMinor(balanceMinor)}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _partiesRepo.delete(widget.partyType, record.id!);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم الحذف بنجاح')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e — يمكنك تعطيله بدلاً من الحذف.')),
      );
    }
  }

  Future<void> _openStatement(PartyRecord record, int balanceMinor) async {
    if (record.id == null) return;
    List<Map<String, dynamic>> lines = [];
    String? err;
    try {
      lines = await _reportsRepo.getPartyMovement(widget.partyType.dbValue, record.id!);
    } catch (e) {
      err = e.toString();
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'كشف حركة: ${record.name}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'الرصيد الحالي: ${AppFormatters.formatMoneyMinor(balanceMinor)}',
                style: const TextStyle(color: Colors.cyanAccent),
              ),
              if (record.address != null && record.address!.isNotEmpty)
                Text('العنوان: ${record.address}', style: const TextStyle(color: Colors.white70)),
              const Divider(height: 18),
              Expanded(
                child: err != null
                    ? Center(child: Text(err))
                    : lines.isEmpty
                        ? const Center(child: Text('لا توجد قيود مرتبطة بهذا الطرف'))
                        : ListView.builder(
                            controller: controller,
                            itemCount: lines.length,
                            itemBuilder: (_, i) {
                              final row = lines[i];
                              final debit = (row['debit_minor'] as int?) ?? 0;
                              final credit = (row['credit_minor'] as int?) ?? 0;
                              return ListTile(
                                dense: true,
                                title: Text('${row['reference'] ?? ''} - ${row['account_name'] ?? ''}'),
                                subtitle: Text((row['description'] ?? '').toString()),
                                trailing: Text(
                                  debit > 0
                                      ? '+${AppFormatters.formatMoneyMinor(debit)}'
                                      : '-${AppFormatters.formatMoneyMinor(credit)}',
                                  style: TextStyle(
                                    color: debit > 0 ? Colors.greenAccent : Colors.orangeAccent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'إظهار المعطلين',
            icon: Icon(_includeInactive ? Icons.visibility : Icons.visibility_off),
            onPressed: () {
              setState(() => _includeInactive = !_includeInactive);
              _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.accentBlue,
        onPressed: () => _showPartyDialog(),
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'بحث بالاسم أو الهاتف...',
                prefixIcon: Icon(Icons.search, color: Colors.white54),
              ),
              onChanged: (v) {
                _search = v;
                _load();
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : _items.isEmpty
                        ? const Center(child: Text('لا توجد سجلات'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: _items.length,
                              itemBuilder: (_, i) {
                                final record = _items[i]['record'] as PartyRecord;
                                final balance = (_items[i]['balance_minor'] as int?) ?? 0;
                                return Card(
                                  child: ListTile(
                                    onTap: () => _openStatement(record, balance),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            record.name,
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        if (!record.isActive)
                                          const Chip(
                                            label: Text('معطّل', style: TextStyle(fontSize: 11)),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      'هاتف: ${(record.phone == null || record.phone!.isEmpty) ? '-' : record.phone}'
                                      '  |  الرصيد: ${AppFormatters.formatMoneyMinor(balance)}',
                                    ),
                                    trailing: PopupMenuButton<String>(
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          _showPartyDialog(existing: record);
                                        } else if (action == 'toggle') {
                                          _toggleActive(record);
                                        } else if (action == 'delete') {
                                          _confirmAndDelete(record, balance);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                                        PopupMenuItem(
                                          value: 'toggle',
                                          child: Text(record.isActive ? 'تعطيل' : 'تفعيل'),
                                        ),
                                        const PopupMenuItem(value: 'delete', child: Text('حذف')),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
