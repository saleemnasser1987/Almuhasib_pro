import 'package:flutter/material.dart';
import '../core/database/app_database.dart';

const _bg = Color(0xFF090A0D);
const _card = Color(0xFF13161D);
const _card2 = Color(0xFF0E1015);
const _gold = Color(0xFFD4AF37);
const _green = Color(0xFF00D99A);
const _red = Color(0xFFFF2D55);
const _blue = Color(0xFF2196F3);
const _amber = Color(0xFFFFB020);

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
            'قطع الغيار 🔧',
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
              Tab(text: 'قطع الغيار في المخزون'),
              Tab(text: 'تشليح - جوال خربان'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tab,
          children: const [
            PartsInventoryTab(),
            ScrapTab(),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// تبويب 1: قطع الغيار في المخزون
// الفلتر: category == 'شاشات وقطع غيار' - نفس فلتر HTML
// =====================================================================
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
  final _search = TextEditingController();

  List<Map<String, Object?>> _parts = [];
  String _stockFilter = 'ALL';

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
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.database;
    final q = _search.text.trim();
    List<Map<String, Object?>> rows;
    if (q.isEmpty) {
      rows = await db.query(
        'products',
        where: "category='شاشات وقطع غيار' AND active=1",
        orderBy: 'name ASC',
      );
    } else {
      rows = await db.query(
        'products',
        where: "category='شاشات وقطع غيار' AND active=1 AND name LIKE ?",
        whereArgs: ['%$q%'],
        orderBy: 'name ASC',
      );
    }
    if (_stockFilter == 'AVAILABLE') {
      rows = rows
          .where((p) => ((p['stock_milli'] as int? ?? 0) > 0))
          .toList();
    } else if (_stockFilter == 'OUT') {
      rows = rows
          .where((p) => ((p['stock_milli'] as int? ?? 0) <= 0))
          .toList();
    }
    if (mounted) setState(() => _parts = rows);
  }

  Future<void> _addPart() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسم القطعة *')),
      );
      return;
    }
    final qty = int.tryParse(_qty.text.trim()) ?? 1;
    if (qty < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الكمية لازم تكون 1 أو أكثر')),
      );
      return;
    }
    final db = await AppDatabase.instance.database;
    final costMinor =
        ((double.tryParse(_cost.text.trim().replaceAll(',', '.')) ?? 0) * 100)
            .round();
    final wholesaleMinor =
        ((double.tryParse(_wholesale.text.trim().replaceAll(',', '.')) ?? 0) *
                100)
            .round();
    final retailMinor =
        ((double.tryParse(_retail.text.trim().replaceAll(',', '.')) ?? 0) * 100)
            .round();

    await db.insert('products', {
      'name': _name.text.trim(),
      'category': 'شاشات وقطع غيار',
      'barcode': 'PRT-${DateTime.now().millisecondsSinceEpoch}',
      'stock_milli': qty * 1000,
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

  Future<void> _withdraw(Map<String, Object?> p) async {
    final qty = ((p['stock_milli'] as int? ?? 0) / 1000);
    if (qty < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('القطعة غير متوفرة في المخزون')),
      );
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.rawUpdate(
      'UPDATE products SET stock_milli = stock_milli - 1000 WHERE id=?',
      [p['id']],
    );
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم سحب قطعة للتركيب')),
      );
    }
  }

  Future<void> _addQty(Map<String, Object?> p) async {
    final ctrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: Text(
            'إضافة كمية - ${p['name'] ?? ''}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'الكمية',
              labelStyle: TextStyle(color: Colors.white70),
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
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    final add = int.tryParse(ctrl.text.trim()) ?? 0;
    ctrl.dispose();
    if (ok != true || add < 1) return;
    final db = await AppDatabase.instance.database;
    await db.rawUpdate(
      'UPDATE products SET stock_milli = stock_milli + ? WHERE id=?',
      [add * 1000, p['id']],
    );
    await _load();
  }

  Future<void> _editPrices(Map<String, Object?> p) async {
    final cost = TextEditingController(
      text: (((p['avg_cost_minor'] as int? ?? p['last_cost_minor'] as int? ?? 0) /
              100))
          .toStringAsFixed(0),
    );
    final wholesale = TextEditingController(
      text: (((p['wholesale_price_minor'] as int? ?? 0) / 100))
          .toStringAsFixed(0),
    );
    final retail = TextEditingController(
      text: (((p['sell_price_minor'] as int? ?? 0) / 100)).toStringAsFixed(0),
    );
    final name = TextEditingController(text: (p['name'] as String?) ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text(
            'تعديل القطعة',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'اسم القطعة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'التكلفة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wholesale,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'سعر الجملة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: retail,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    final newName =
        name.text.trim().isEmpty ? (p['name'] as String? ?? '') : name.text.trim();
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

    name.dispose();
    cost.dispose();
    wholesale.dispose();
    retail.dispose();

    if (ok != true) return;
    final db = await AppDatabase.instance.database;
    await db.update(
      'products',
      {
        'name': newName,
        'last_cost_minor': costMinor,
        'avg_cost_minor': costMinor,
        'wholesale_price_minor': wholesaleMinor,
        'sell_price_minor': retailMinor,
      },
      where: 'id=?',
      whereArgs: [p['id']],
    );
    await _load();
  }

  Future<void> _delete(Map<String, Object?> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text(
            'حذف القطعة؟',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'هل تريد حذف ${p['name'] ?? ''} من المخزون؟',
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
    await db.update('products', {'active': 0}, where: 'id=?', whereArgs: [p['id']]);
    await _load();
  }

  Widget _filterChip(String value, String label) {
    final selected = _stockFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: _gold,
      labelStyle: TextStyle(
        color: selected ? Colors.black : Colors.white,
        fontWeight: FontWeight.bold,
      ),
      onSelected: (_) {
        setState(() => _stockFilter = value);
        _load();
      },
    );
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
                    'إضافة قطعة غيار للمخزون',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _f(_name, 'اسم القطعة * - مثال: شاشة A54 وكالة / بطارية iPhone 12'),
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
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _addPart,
                    child: const Text(
                      'إضافة للمخزون',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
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
            decoration: const InputDecoration(
              hintText: 'بحث في القطع...',
              hintStyle: TextStyle(color: Colors.white38),
              prefixIcon: Icon(Icons.search, color: Colors.white70),
              filled: true,
              fillColor: _card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('ALL', 'الكل'),
                const SizedBox(width: 6),
                _filterChip('AVAILABLE', 'المتوفرة فقط'),
                const SizedBox(width: 6),
                _filterChip('OUT', 'النافذة'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ...(_parts.isEmpty
              ? [
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'لا توجد قطع غيار',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ]
              : _parts.map((p) {
                  final qty = ((p['stock_milli'] as int? ?? 0) / 1000);
                  final cost = ((p['avg_cost_minor'] as int? ??
                          p['last_cost_minor'] as int? ??
                          0) /
                      100);
                  final wholesale =
                      ((p['wholesale_price_minor'] as int? ?? 0) / 100);
                  final sell = ((p['sell_price_minor'] as int? ?? 0) / 100);
                  final profit = sell - cost;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (p['name'] as String?) ?? '',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'باركود: ${p['barcode'] ?? '-'}',
                                    style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: (qty > 0 ? _gold : _red)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                qty > 0
                                    ? 'متبقي: ${qty.toStringAsFixed(0)}'
                                    : 'نافذة',
                                style: TextStyle(
                                  color: qty > 0 ? _gold : _red,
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
                            const SizedBox(width: 6),
                            Expanded(
                              child: _mini(
                                'الجملة',
                                '${wholesale.toStringAsFixed(0)} ر.ي',
                                _blue,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _mini(
                                'القطاعي',
                                '${sell.toStringAsFixed(0)} ر.ي',
                                _green,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _mini(
                                'الفائدة',
                                '${profit.toStringAsFixed(0)} ر.ي',
                                _amber,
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
                                onPressed: () => _withdraw(p),
                                child: const Text('سحب للتركيب'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _blue,
                                ),
                                onPressed: () => _addQty(p),
                                child: const Text('+ إضافة كمية'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _gold,
                                  side: const BorderSide(color: _gold),
                                ),
                                onPressed: () => _editPrices(p),
                                child: const Text('تعديل الأسعار'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () => _delete(p),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _red.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.delete_outline,
                                  color: _red,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                })),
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
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
}

// =====================================================================
// تبويب 2: تشليح - شراء جوال خربان وتفكيكه
// =====================================================================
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
          ((double.tryParse(_cost.text.trim().replaceAll(',', '.')) ?? 0) * 100)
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
            'تفكيك: ${scrap['device'] ?? ''}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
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
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'تكلفة القطعة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wholesale,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'سعر الجملة',
                    labelStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: retail,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                    labelText: 'القطع المتوقعة - مثال: شاشة، بطارية، كاميرا',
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
            final done = status == 'تم التفكيك';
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
                          color: (done ? _green : _gold).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: done ? _green : _gold,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'البائع: ${s['seller'] ?? ''} • ${s['seller_phone'] ?? ''}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  Text(
                    'القطع: ${s['parts_desc'] ?? ''}',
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
}
