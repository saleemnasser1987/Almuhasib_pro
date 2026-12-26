import 'package:flutter/material.dart';
import '../core/database/app_database.dart';

const _bg = Color(0xFF090A0D);
const _card = Color(0xFF13161D);
const _card2 = Color(0xFF0E1015);
const _gold = Color(0xFFD4AF37);
const _green = Color(0xFF00D99A);
const _red = Color(0xFFFF2D55);
const _blue = Color(0xFF2196F3);


InputDecoration _darkFieldDeco({String? label, String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: const Color(0xFF0E1015),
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
      borderSide: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
    ),
  );
}

class PartsScreen extends StatefulWidget {
  const PartsScreen({super.key});

  @override
  State<PartsScreen> createState() => _PartsScreenState();
}

class _PartsScreenState extends State<PartsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _bg,
            elevation: 0,
            centerTitle: true,
            title: const Text(
              'قطع الغيار 🔧',
              style: TextStyle(color: _gold, fontWeight: FontWeight.bold),
            ),
            bottom: TabBar(
              controller: _tab,
              indicatorColor: _gold,
              labelColor: _gold,
              unselectedLabelColor: Colors.white70,
              tabs: const [
                Tab(text: 'قطع الغيار في المخزون'),
                Tab(text: 'تشليح - جوال خربان'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tab,
            children: const [PartsInventoryTab(), ScrapTab()],
          ),
        ),
      );
}

// ================= 1. قطع الغيار في المخزون =================
// نفس فلتر HTML: category == 'شاشات وقطع غيار'
class PartsInventoryTab extends StatefulWidget {
  const PartsInventoryTab({super.key});

  @override
  State<PartsInventoryTab> createState() => _PartsInventoryTabState();
}

class _PartsInventoryTabState extends State<PartsInventoryTab> {
  final _name = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _cost = TextEditingController(text: '0');
  final _wholesale = TextEditingController(text: '0');
  final _retail = TextEditingController(text: '0');
  List<Map<String, Object?>> _parts = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _cost.dispose();
    _wholesale.dispose();
    _retail.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      "SELECT * FROM products WHERE category='شاشات وقطع غيار' AND active=1 ORDER BY name ASC",
    );
    if (mounted) setState(() => _parts = rows);
  }

  Future<void> _addPart() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسم القطعة')),
      );
      return;
    }
    final db = await AppDatabase.instance.database;
    final qtyInt = (int.tryParse(_qty.text.trim()) ?? 1).clamp(1, 1000000);
    final costMinor =
        ((double.tryParse(_cost.text.trim().replaceAll(',', '.')) ?? 0) * 100)
            .round();
    final wholesaleMinor =
        ((double.tryParse(_wholesale.text.trim().replaceAll(',', '.')) ?? 0) *
                100)
            .round();
    final retailMinor =
        ((double.tryParse(_retail.text.trim().replaceAll(',', '.')) ?? 0) *
                100)
            .round();

    await db.insert('products', {
      'name': _name.text.trim(),
      'category': 'شاشات وقطع غيار',
      'barcode': 'PRT-${DateTime.now().millisecondsSinceEpoch}',
      'stock_milli': qtyInt * 1000,
      'last_cost_minor': costMinor,
      'avg_cost_minor': costMinor,
      'wholesale_price_minor': wholesaleMinor,
      'sell_price_minor': retailMinor,
      'active': 1,
    });
    _name.clear();
    _qty.text = '1';
    _cost.text = '0';
    _wholesale.text = '0';
    _retail.text = '0';
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إضافة القطعة للمخزون')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _parts.where((p) {
      if (_search.isEmpty) return true;
      final name = ((p['name'] as String?) ?? '').toLowerCase();
      return name.contains(_search.toLowerCase());
    }).toList();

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
                    'إضافة قطعة غيار للمخزون',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _f(_name, 'اسم القطعة * - مثال: شاشة A54 وكالة'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _f(_qty, 'الكمية', kb: TextInputType.number),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _f(
                        _cost,
                        'التكلفة',
                        kb: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _f(
                        _wholesale,
                        'سعر الجملة',
                        kb: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _f(
                        _retail,
                        'سعر القطاعي',
                        kb: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: _addPart,
                    child: const Text('إضافة للمخزون'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (v) => setState(() => _search = v.trim()),
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'بحث في القطع...',
              hintStyle: TextStyle(color: Colors.white38),
              filled: true,
              fillColor: _card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...list.map((p) {
            final stockMilli = (p['stock_milli'] as int?) ?? 0;
            final qty = stockMilli / 1000;
            final avgCost = p['avg_cost_minor'] as int?;
            final lastCost = p['last_cost_minor'] as int?;
            final cost = (avgCost ?? lastCost ?? 0) / 100;
            final sell = ((p['sell_price_minor'] as int?) ?? 0) / 100;
            final partName = (p['name'] as String?) ?? '';
            final partId = p['id'];

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          partName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'متبقي: ${qty.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _mini(
                          'التكلفة',
                          '${cost.toStringAsFixed(0)} ر.ي',
                          _red,
                        ),
                      ),
                      Expanded(
                        child: _mini(
                          'سعر البيع',
                          '${sell.toStringAsFixed(0)} ر.ي',
                          _green,
                        ),
                      ),
                      Expanded(
                        child: _mini(
                          'الفائدة',
                          '${(sell - cost).toStringAsFixed(0)} ر.ي',
                          _blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                          ),
                          onPressed: () async {
                            final db = await AppDatabase.instance.database;
                            if (stockMilli < 1000) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('القطعة غير متوفرة'),
                                ),
                              );
                              return;
                            }
                            await db.rawUpdate(
                              'UPDATE products SET stock_milli = stock_milli - 1000 WHERE id=?',
                              [partId],
                            );
                            await _load();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم سحب قطعة للتركيب'),
                              ),
                            );
                          },
                          child: const Text('سحب للتركيب'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _blue,
                          ),
                          onPressed: () async {
                            final c = TextEditingController(text: '1');
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                backgroundColor: _card,
                                title: Text(
                                  'إضافة كمية - $partName',
                                  style: const TextStyle(color: Colors.white),
                                ),
                                content: TextField(
                                  controller: c,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: const InputDecoration(
                                    labelText: 'الكمية',
                                    labelStyle: TextStyle(color: Colors.white70),
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: const Text(
                                      'إلغاء',
                                      style: TextStyle(color: _gold),
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: const Text('إضافة'),
                                  ),
                                ],
                              ),
                            );
                            final addQty = (int.tryParse(c.text.trim()) ?? 1)
                                .clamp(1, 1000000);
                            c.dispose();
                            if (ok == true) {
                              final db = await AppDatabase.instance.database;
                              await db.rawUpdate(
                                'UPDATE products SET stock_milli = stock_milli + ? WHERE id=?',
                                [addQty * 1000, partId],
                              );
                              await _load();
                            }
                          },
                          child: const Text('+ إضافة كمية'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد قطع غيار',
                style: TextStyle(color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String label, {TextInputType? kb}) =>
      TextField(
        controller: c,
        keyboardType: kb,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          filled: true,
          fillColor: _card2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      );

  Widget _mini(String label, String val, Color c) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: _card2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            const SizedBox(height: 2),
            Text(
              val,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
}

// ================= 2. تشليح - شراء جوال خربان وتفكيكه =================
class ScrapTab extends StatefulWidget {
  const ScrapTab({super.key});

  @override
  State<ScrapTab> createState() => _ScrapTabState();
}

class _ScrapTabState extends State<ScrapTab> {
  final _device = TextEditingController();
  final _seller = TextEditingController();
  final _phone = TextEditingController();
  final _cost = TextEditingController(text: '0');
  final _partsDesc = TextEditingController();
  List<Map<String, Object?>> _list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _device.dispose();
    _seller.dispose();
    _phone.dispose();
    _cost.dispose();
    _partsDesc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('scrap_phones', orderBy: 'id DESC');
    if (mounted) setState(() => _list = rows);
  }

  Future<void> _addScrap() async {
    if (_device.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب نوع الجوال الخربان')),
      );
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.insert('scrap_phones', {
      'device': _device.text.trim(),
      'seller': _seller.text.trim(),
      'seller_phone': _phone.text.trim(),
      'cost_minor':
          ((double.tryParse(_cost.text.trim().replaceAll(',', '.')) ?? 0) *
                  100)
              .round(),
      'parts_desc':
          _partsDesc.text.trim().isEmpty ? 'غير محدد' : _partsDesc.text.trim(),
      'status': 'بانتظار التفكيك',
    });
    _device.clear();
    _seller.clear();
    _phone.clear();
    _cost.text = '0';
    _partsDesc.clear();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل جوال التشليح')),
      );
    }
  }

  Future<void> _dismantle(Map<String, Object?> scrap) async {
    final partName = TextEditingController();
    final qty = TextEditingController(text: '1');
    final cost = TextEditingController(text: '0');
    final wholesale = TextEditingController(text: '0');
    final retail = TextEditingController(text: '0');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: Text(
            'تفكيك: ${(scrap['device'] as String?) ?? ''}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: partName,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText:
                        'اسم القطعة الشغالة * - مثال: شاشة، بطارية، كاميرا',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qty,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'الكمية',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cost,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'تكلفة القطعة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wholesale,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'سعر الجملة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: retail,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'سعر القطاعي',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('إلغاء', style: TextStyle(color: _gold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('إدخال للمخزون'),
            ),
          ],
        ),
      ),
    );

    final trimmedPartName = partName.text.trim();
    final qtyInt = (int.tryParse(qty.text.trim()) ?? 1).clamp(1, 1000000);
    final costMinor =
        ((double.tryParse(cost.text.trim().replaceAll(',', '.')) ?? 0) * 100)
            .round();
    final wholesaleMinor =
        ((double.tryParse(wholesale.text.trim().replaceAll(',', '.')) ?? 0) *
                100)
            .round();
    final retailMinor =
        ((double.tryParse(retail.text.trim().replaceAll(',', '.')) ?? 0) * 100)
            .round();

    partName.dispose();
    qty.dispose();
    cost.dispose();
    wholesale.dispose();
    retail.dispose();

    if (ok != true || trimmedPartName.isEmpty) return;

    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final pid = await txn.insert('products', {
        'name': trimmedPartName,
        'category': 'شاشات وقطع غيار',
        'barcode': 'PRT-${DateTime.now().millisecondsSinceEpoch}',
        'stock_milli': qtyInt * 1000,
        'last_cost_minor': costMinor,
        'avg_cost_minor': costMinor,
        'wholesale_price_minor': wholesaleMinor,
        'sell_price_minor': retailMinor,
        'active': 1,
      });
      await txn.insert('scrap_parts', {
        'scrap_id': scrap['id'],
        'part_name': trimmedPartName,
        'qty': qtyInt,
        'cost_minor': costMinor,
        'product_id': pid,
      });
      await txn.update(
        'scrap_phones',
        {'status': 'تم التفكيك'},
        where: 'id=?',
        whereArgs: [scrap['id']],
      );
    });
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إدخال القطعة للمخزون ✅')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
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
                      'شراء جوال خربان - تشليح',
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
                      labelText: 'نوع الجوال الخربان * - مثال: iPhone 12 طافي',
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _seller,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'اسم البائع',
                            labelStyle: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'رقم البائع',
                            labelStyle: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _cost,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(color: _red),
                    decoration: const InputDecoration(
                      labelText: 'سعر شراء الجوال الخربان',
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _partsDesc,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText:
                          'القطع المتوقعة - مثال: شاشة، بطارية، كاميرا',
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
                      onPressed: _addScrap,
                      child: const Text('تسجيل جوال التشليح'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ..._list.map((s) {
              final status = (s['status'] as String?) ?? 'بانتظار التفكيك';
              final isDone = status == 'تم التفكيك';
              final costMinor = (s['cost_minor'] as int?) ?? 0;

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
                            (s['device'] as String?) ?? '',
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
                            color: (isDone ? _green : _gold)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: isDone ? _green : _gold,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'البائع: ${(s['seller'] as String?) ?? ''} • ${(s['seller_phone'] as String?) ?? ''}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      'القطع: ${(s['parts_desc'] as String?) ?? ''}',
                      style: const TextStyle(color: _green, fontSize: 12),
                    ),
                    Text(
                      'سعر الشراء: ${(costMinor / 100).toStringAsFixed(0)} ر.ي',
                      style: const TextStyle(
                        color: _red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => _dismantle(s),
                        child: const Text('🔧 تفكيك وإدخال القطع للمخزون'),
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (_list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'لا توجد جوالات تشليح',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
          ],
        ),
      );
}
