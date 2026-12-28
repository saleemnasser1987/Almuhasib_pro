import 'package:flutter/material.dart';
import '../services/purchase_return_service.dart';
import '../services/sales_return_service.dart';
import '../utils/formatters.dart';

class SalesReturnScreen extends StatefulWidget {
  const SalesReturnScreen({super.key, this.purchase = false, this.number = ''});
  final String number;
  final bool purchase;
  @override
  State<SalesReturnScreen> createState() => _SalesReturnScreenState();
}

class _SalesReturnScreenState extends State<SalesReturnScreen> {
  final number = TextEditingController();
  List<Map<String, Object?>> items = [];
  String loaded = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    number.text = widget.number;
    if (widget.number.isNotEmpty) _search();
  }

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _search() async {
    loaded = number.text;
    final rows = await (widget.purchase
        ? PurchaseReturnService().items(loaded)
        : SalesReturnService().items(loaded));
    if (!mounted) return;
    setState(() => items = rows);
    if (rows.isEmpty) _say('لا توجد فاتورة مرحّلة بهذا الرقم');
  }

  Future<void> _return(Map<String, Object?> item, int max) async {
    var text = '';
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${item['description']}'),
        content: TextField(
 style: const TextStyle(color: Colors.black87),
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: 'الكمية (المتاح ${AppFormatters.formatQtyMilli(max)})'),
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, text), child: const Text('تأكيد المرتجع')),
        ],
      ),
    );
    final value = double.tryParse((input ?? '').trim());
    if (value == null || busy || !mounted) return;
    busy = true;
    try {
      final (amount, refund) =
          await (widget.purchase
          ? PurchaseReturnService().returnItem(item['id'] as int, (value * 1000).round())
          : SalesReturnService().returnItem(item['id'] as int, (value * 1000).round()));
      if (!mounted) return;
      _say('قيمة المرتجع ${AppFormatters.formatMoneyMinor(amount)}، '
          '${widget.purchase ? 'يُسترد من المورد' : 'يُرد للعميل'} نقداً ${AppFormatters.formatMoneyMinor(refund)}');
      await _search();
    } catch (e) {
      if (mounted) _say(e is StateError ? e.message : 'تعذر المرتجع: $e');
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(widget.purchase ? 'مرتجع مشتريات' : 'مرتجع مبيعات')),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            TextField(
 style: const TextStyle(color: Colors.black87),
              controller: number,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'رقم الفاتورة',
                suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search),
              ),
            ),
            for (final item in items)
              Builder(builder: (_) {
                final max = (item['qty_milli'] as int) - (item['returned'] as num).toInt();
                return ListTile(
                  title: Text('${item['description']}'),
                  subtitle: Text('المتاح للإرجاع: ${AppFormatters.formatQtyMilli(max)}'),
                  trailing: const Icon(Icons.assignment_return),
                  enabled: max > 0,
                  onTap: () => _return(item, max),
                );
              }),
          ]),
        ),
      );
}
