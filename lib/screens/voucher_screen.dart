import 'package:flutter/material.dart';
import '../core/database/app_database.dart';
import '../repositories/cashbox_repository.dart';
import '../services/report_pdf.dart';
import '../utils/amounts.dart';
import '../utils/formatters.dart';
import '../widgets/money_account_picker.dart';

/// سند قبض أو صرف على حساب عميل أو مورد.
class VoucherScreen extends StatefulWidget {
  const VoucherScreen({super.key});
  @override
  State<VoucherScreen> createState() => _VoucherScreenState();
}

class _VoucherScreenState extends State<VoucherScreen> {
  bool receipt = true, saving = false;
  String party = 'customer', method = 'cash';
  int? partyId, accountId;
  List<Map<String, Object?>> parties = [], recent = [];
  final amount = TextEditingController();
  final note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final asked = party;
    final rows = await db.query(asked == 'customer' ? 'customers' : 'suppliers',
        columns: ['id', 'name'], where: 'active=1', orderBy: 'name');
    final last = await db.rawQuery('''
      SELECT v.id, v.voided, v.sale_id, v.purchase_id, v.party_type, v.party_id, v.description, v.created_at, v.voucher_number, v.voucher_type, v.amount_minor,
        CASE v.party_type
          WHEN 'customer' THEN (SELECT name FROM customers WHERE id=v.party_id)
          WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id=v.party_id)
        END AS name
      FROM vouchers v ORDER BY v.id DESC LIMIT 20''');
    if (mounted && asked == party) {
      setState(() {
        parties = rows;
        recent = last;
      });
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _cancel(Map<String, Object?> v, bool edit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(edit ? 'تعديل السند' : 'إلغاء السند'),
        content: Text(edit
            ? 'سيُلغى السند ${v['voucher_number']} وتُعبأ بياناته لتحفظه من جديد.'
            : 'إلغاء السند ${v['voucher_number']}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await CashboxRepository().voidVoucher(v['id'] as int);
      if (!mounted) return;
      if (edit) {
        setState(() {
          receipt = v['voucher_type'] == 'receipt';
          party = '${v['party_type']}';
          parties = [];
          partyId = v['party_id'] as int?;
          amount.text = amountText((v['amount_minor'] as int) / 100);
          note.text = '${v['description'] ?? ''}';
        });
        _say('عدّل البيانات واختر الصندوق ثم احفظ');
      }
      await _load();
    } catch (e) {
      if (mounted) _say(e is StateError ? e.message : 'تعذر الإلغاء: $e');
    }
  }

  Future<void> _save() async {
    if (saving) return;
    final id = partyId;
    var minor = 0;
    try {
      minor = AppFormatters.parseMoneyToMinor(amount.text);
    } catch (_) {}
    if (id == null || minor <= 0) return _say('اختر الاسم واكتب مبلغاً صحيحاً');
    setState(() => saving = true);
    try {
      final repo = CashboxRepository();
      final save = receipt ? repo.recordReceipt : repo.recordPayment;
      await save(
          partyType: party,
          partyId: id,
          amountMinor: minor,
          paymentMethod: method,
          accountId: accountId,
          description: note.text.trim().isEmpty ? null : note.text.trim());
      if (!mounted) return;
      amount.clear();
      note.clear();
      _say('تم حفظ السند');
      await _load();
    } catch (e) {
      if (mounted) _say('تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _choice<T>(Map<T, String> options, T value, void Function(T) onPick) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SegmentedButton<T>(
          segments: [
            for (final e in options.entries)
              ButtonSegment(value: e.key, label: Text(e.value)),
          ],
          selected: {value},
          onSelectionChanged: (v) => onPick(v.first),
        ),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('سندات القبض والصرف')),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            _choice({true: 'قبض (استلمت)', false: 'صرف (دفعت)'}, receipt,
                (v) => setState(() => receipt = v)),
            _choice({'customer': 'عميل', 'supplier': 'مورد'}, party, (v) {
              setState(() {
                party = v;
                partyId = null;
                parties = [];
              });
              _load();
            }),
            MoneyAccountPicker(onChanged: (id, isBank) {
              accountId = id;
              method = isBank ? 'bank' : 'cash';
            }),
            DropdownButtonFormField<int>(
              key: ValueKey('$party-${parties.length}-$partyId'),
              initialValue: partyId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الاسم'),
              items: [
                for (final p in parties)
                  DropdownMenuItem(value: p['id'] as int, child: Text('${p['name']}')),
              ],
              onChanged: (v) => partyId = v,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amount,
              inputFormatters: [ThousandsFormatter()],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ'),
            ),
            const SizedBox(height: 10),
            TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'البيان')),
            const SizedBox(height: 12),
            FilledButton(onPressed: saving ? null : _save, child: const Text('حفظ السند')),
            const SizedBox(height: 16),
            for (final v in recent)
              ListTile(
                onTap: v['voided'] == 1 ? null : () => exportTable(
                  context,
                  '${v['voucher_type'] == 'receipt' ? 'سند قبض' : 'سند صرف'} ${v['voucher_number']}',
                  [
                    'الاسم: ${v['name'] ?? ''}',
                    'التاريخ: ${'${v['created_at']}'.substring(0, 10)}',
                  ],
                  ['البيان', 'المبلغ'],
                  [
                    [
                      '${v['description'] ?? ''}',
                      AppFormatters.formatMoneyMinor(v['amount_minor'] as int),
                    ]
                  ],
                ),
                title: Text(
                    '${v['voucher_type'] == 'receipt' ? 'قبض' : 'صرف'}: ${v['name'] ?? ''}'),
                subtitle: Text('${v['voucher_number']}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(AppFormatters.formatMoneyMinor(v['amount_minor'] as int)),
                  if (v['voided'] == 0 && v['sale_id'] == null && v['purchase_id'] == null)
                    PopupMenuButton<bool>(
                      onSelected: (edit) => _cancel(v, edit),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: true, child: Text('تعديل')),
                        PopupMenuItem(value: false, child: Text('إلغاء')),
                      ],
                    )
                  else if (v['voided'] == 1)
                    const Text('  ملغى'),
                ]),
              ),
          ]),
        ),
      );
}
