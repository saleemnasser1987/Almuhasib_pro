import '../widgets/lock_gate.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../repositories/settings_repository.dart';
import '../services/app_lock_service.dart';
import '../theme/app_theme.dart';
import 'backup_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic> _config = SettingsRepository.instance.notifier.value.toMap();

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final loaded = await SettingsRepository.instance.load();
    if (!mounted) return;
    setState(() => _config = loaded.toMap());
  }

  Future<void> _persistConfig(
    Map<String, dynamic> next, {
    String? snackMessage,
  }) async {
    final saved = await SettingsRepository.instance.saveMap(next);
    if (!mounted) return;
    setState(() => _config = saved.toMap());
    if (snackMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(snackMessage)));
    }
  }

  Future<void> _resetDefaults() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('استعادة الإعدادات الافتراضية'),
        content: const Text('هل تريد إعادة جميع الإعدادات إلى قيمها الافتراضية؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('استعادة', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final reset = await SettingsRepository.instance.resetToDefaults();
    if (!mounted) return;
    setState(() => _config = reset.toMap());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت استعادة الإعدادات الافتراضية')),
    );
  }

  Future<void> _openSubPage(Widget page) async {
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (updated != null && mounted) {
      await _persistConfig(updated, snackMessage: 'تم حفظ الإعدادات بنجاح');
    }
  }

  Future<void> _toggleAppLock() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(appLockKey) ?? false;
    final pin = westernDigits(await AppLockService.getPin());
    if (!mounted) return;
    var typed = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(enabled ? 'إيقاف قفل التطبيق' : 'تفعيل قفل التطبيق'),
        content: TextField(
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'رمز PIN الحالي'),
          onChanged: (v) => typed = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, westernDigits(typed) == pin),
              child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok == null || !mounted) return;
    if (ok) await prefs.setBool(appLockKey, !enabled);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!ok
            ? 'رمز غير صحيح'
            : enabled
                ? 'تم إيقاف القفل'
                : 'تم تفعيل القفل')));
  }

  Future<void> _cashierDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final manager = westernDigits(await AppLockService.getPin());
    if (!mounted) return;
    void say(String text) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    if (manager == '1234') return say('غيّر رمز المدير 1234 أولاً');
    var typed = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رمز الكاشير'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: '${manager.length} أرقام، أو اتركه فارغاً للحذف'),
          onChanged: (v) => typed = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final pin = westernDigits(typed.trim());
    if (pin.isEmpty) {
      await prefs.remove(cashierPinKey);
      if (mounted) say('حُذف مستخدم الكاشير');
      return;
    }
    if (!RegExp(r'^\d+$').hasMatch(pin) || pin.length != manager.length || pin == manager) {
      return say('الرمز يجب أن يكون ${manager.length} أرقام ومختلفاً عن رمز المدير');
    }
    await prefs.setString(cashierPinKey, pin);
    await prefs.setBool(appLockKey, true);
    if (mounted) say('تم حفظ رمز الكاشير وتفعيل القفل');
  }

  Future<void> _changePinDialog() async {
    final currentPin = await AppLockService.getPin();
    if (!mounted) return;

    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('تغيير رمز PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(hintText: 'رمز PIN الحالي'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(hintText: 'رمز PIN الجديد (4 أرقام على الأقل)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'تأكيد رمز PIN الجديد',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
              onPressed: () {
                final cur = currentCtrl.text.trim();
                final nextPin = newCtrl.text.trim();
                final conf = confirmCtrl.text.trim();
                if (cur != currentPin) {
                  setLocalState(() => errorText = 'رمز PIN الحالي غير صحيح');
                  return;
                }
                if (nextPin.length < 4) {
                  setLocalState(() => errorText = 'يجب أن يتكون الرمز من 4 أرقام على الأقل');
                  return;
                }
                if (nextPin != conf) {
                  setLocalState(() => errorText = 'تأكيد الرمز غير متطابق');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    final newPinValue = newCtrl.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      currentCtrl.dispose();
      newCtrl.dispose();
      confirmCtrl.dispose();
    });

    if (saved == true && newPinValue.isNotEmpty) {
      await AppLockService.setPin(newPinValue);
      await (await SharedPreferences.getInstance()).setBool(appLockKey, true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث رمز PIN بنجاح')),
      );
    }
  }

  Future<void> _editSimpleValue({
    required String title,
    required String keyName,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
  }) async {
    final ctrl = TextEditingController(text: (_config[keyName] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: keyboardType,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    final val = ctrl.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (ok == true && val.isNotEmpty && mounted) {
      await _persistConfig({..._config, keyName: val}, snackMessage: 'تم حفظ الإعدادات بنجاح');
    }
  }

  Future<void> _annualClosing() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('تأكيد الإقفال السنوي'),
        content: const Text('هل تريد تسجيل نقطة إقفال سنوي للبيانات الحالية؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final prefs = await SharedPreferences.getInstance();
    final iso = DateTime.now().toIso8601String();
    await prefs.setString('last_annual_closing', iso);
    await _persistConfig(
      {..._config, 'lastAnnualClosing': iso.substring(0, 16)},
      snackMessage: 'تم تسجيل الإقفال السنوي بنجاح',
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = (_config['themeMode'] ?? 'dark').toString();

    final items = <(String, String, VoidCallback)>[
      (
        'إعدادات الفواتير',
        _config['storeNameAr'].toString(),
        () => _openSubPage(_StoreSettingsPage(config: _config)),
      ),
      (
        'إعدادات البيع والشراء',
        'قواعد المخزون والتنبيهات',
        () => _openSubPage(_SalesRulesPage(config: _config)),
      ),
      (
        'إعدادات الطباعة',
        '${_config['printAction']} / طباعة تلقائية',
        () => _openSubPage(_PrintSettingsPage(config: _config)),
      ),
      (
        'إعدادات النظام',
        _config['appLabel'].toString(),
        () => _editSimpleValue(title: 'اسم النظام', keyName: 'appLabel', hint: 'محاسبي برو'),
      ),
      (
        'إعدادات العملة',
        '${_config['currencyName']} (${_config['currencySymbol']})',
        () => _openSubPage(_CurrencyPage(config: _config)),
      ),
      ('قفل التطبيق', 'تفعيل أو إيقاف طلب PIN عند الفتح', _toggleAppLock),
      ('مستخدم الكاشير', 'رمز للموظف: بيع وصيانة فقط', _cashierDialog),
      ('تغيير رمز PIN', 'تحديث رمز الحماية', _changePinDialog),
      ('النسخ الاحتياطي والاستعادة', 'حفظ البيانات أو استرجاعها من ملف', () => _openSubPage(const BackupScreen())),
      ('الإقفال السنوي', _config['lastAnnualClosing'].toString(), _annualClosing),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        actions: [
          IconButton(
            tooltip: 'استعادة الافتراضي',
            icon: const Icon(Icons.restore),
            onPressed: _resetDefaults,
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => ListTile(
          tileColor: AppTheme.cardDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(items[i].$1, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(items[i].$2, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          trailing: const Icon(Icons.chevron_left),
          onTap: items[i].$3,
        ),
      ),
    );
  }
}

class _AppearanceSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _AppearanceSettingsPage({required this.config});

  @override
  State<_AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<_AppearanceSettingsPage> {
  late String _lang;
  late String _theme;

  @override
  void initState() {
    super.initState();
    _lang = (widget.config['languageCode'] ?? 'ar').toString();
    _theme = (widget.config['themeMode'] ?? 'dark').toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المظهر'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'languageCode': _lang,
              'themeMode': _theme,
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            color: AppTheme.cardDark,
            child: Column(
              children: [
                RadioListTile<String>(
                  value: 'ar',
                  groupValue: _lang,
                  title: const Text('العربية'),
                  onChanged: (v) => setState(() => _lang = v ?? 'ar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: AppTheme.cardDark,
            child: Column(
              children: [
                RadioListTile<String>(
                  value: 'dark',
                  groupValue: _theme,
                  title: const Text('الوضع الداكن'),
                  onChanged: (v) => setState(() => _theme = v ?? 'dark'),
                ),
                RadioListTile<String>(
                  value: 'light',
                  groupValue: _theme,
                  title: const Text('الوضع الفاتح'),
                  onChanged: (v) => setState(() => _theme = v ?? 'light'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _StoreSettingsPage({required this.config});

  @override
  State<_StoreSettingsPage> createState() => _StoreSettingsPageState();
}

class _StoreSettingsPageState extends State<_StoreSettingsPage> {
  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late final TextEditingController _invPrefix;
  late final TextEditingController _purPrefix;

  @override
  void initState() {
    super.initState();
    _nameAr = TextEditingController(text: (widget.config['storeNameAr'] ?? '').toString());
    _nameEn = TextEditingController(text: (widget.config['storeNameEn'] ?? '').toString());
    _invPrefix = TextEditingController(text: (widget.config['invoicePrefix'] ?? 'INV-').toString());
    _purPrefix = TextEditingController(text: (widget.config['purchasePrefix'] ?? 'PUR-').toString());
  }

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    _invPrefix.dispose();
    _purPrefix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الفواتير'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'storeNameAr': _nameAr.text.trim(),
              'storeNameEn': _nameEn.text.trim(),
              'invoicePrefix': _invPrefix.text.trim().isEmpty ? 'INV-' : _invPrefix.text.trim(),
              'purchasePrefix': _purPrefix.text.trim().isEmpty ? 'PUR-' : _purPrefix.text.trim(),
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(controller: _nameAr, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: 'اسم الشركة بالعربية')),
          const SizedBox(height: 10),
          TextField(controller: _invPrefix, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: 'بادئة فواتير البيع')),
          const SizedBox(height: 10),
          TextField(controller: _purPrefix, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: 'بادئة فواتير الشراء')),
        ],
      ),
    );
  }
}

class _SalesRulesPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _SalesRulesPage({required this.config});

  @override
  State<_SalesRulesPage> createState() => _SalesRulesPageState();
}

class _SalesRulesPageState extends State<_SalesRulesPage> {
  late bool _blockZero;
  late bool _lowStock;
  late bool _showBalance;

  @override
  void initState() {
    super.initState();
    _blockZero = widget.config['blockSaleOnZeroStock'] == true;
    _lowStock = widget.config['lowStockAlert'] == true;
    _showBalance = widget.config['showPartyBalanceInInvoices'] == true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات البيع والشراء'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'blockSaleOnZeroStock': _blockZero,
              'lowStockAlert': _lowStock,
              'showPartyBalanceInInvoices': _showBalance,
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          SwitchListTile(
            value: _blockZero,
            onChanged: (v) => setState(() => _blockZero = v),
            title: const Text('منع البيع عند نفاد الكمية'),
          ),
          SwitchListTile(
            value: _lowStock,
            onChanged: (v) => setState(() => _lowStock = v),
            title: const Text('تنبيه الحد الأدنى للمخزون'),
          ),
          SwitchListTile(
            value: _showBalance,
            onChanged: (v) => setState(() => _showBalance = v),
            title: const Text('عرض رصيد الطرف في الفواتير'),
          ),
        ],
      ),
    );
  }
}

class _PrintSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _PrintSettingsPage({required this.config});

  @override
  State<_PrintSettingsPage> createState() => _PrintSettingsPageState();
}

class _PrintSettingsPageState extends State<_PrintSettingsPage> {
  late String _action;
  late bool _autoSales;
  late bool _autoPurchases;

  @override
  void initState() {
    super.initState();
    _action = (widget.config['printAction'] ?? 'pdf').toString();
    _autoSales = widget.config['autoPrintSales'] == true;
    _autoPurchases = widget.config['autoPrintPurchases'] == true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الطباعة'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'printAction': _action,
              'autoPrintSales': _autoSales,
              'autoPrintPurchases': _autoPurchases,
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          DropdownButtonFormField<String>(
            value: _action,
            items: const [
              DropdownMenuItem(value: 'pdf', child: Text('فتح كملف PDF')),
              DropdownMenuItem(value: 'direct', child: Text('طباعة مباشرة')),
              DropdownMenuItem(value: 'share', child: Text('مشاركة')),
            ],
            onChanged: (v) => setState(() => _action = v ?? 'pdf'),
          ),
          SwitchListTile(
            value: _autoSales,
            onChanged: (v) => setState(() => _autoSales = v),
            title: const Text('طباعة فواتير البيع تلقائياً'),
          ),
          SwitchListTile(
            value: _autoPurchases,
            onChanged: (v) => setState(() => _autoPurchases = v),
            title: const Text('طباعة فواتير الشراء تلقائياً'),
          ),
        ],
      ),
    );
  }
}

class _CurrencyPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _CurrencyPage({required this.config});

  @override
  State<_CurrencyPage> createState() => _CurrencyPageState();
}

class _CurrencyPageState extends State<_CurrencyPage> {
  late String _name;
  late String _symbol;

  @override
  void initState() {
    super.initState();
    _name = (widget.config['currencyName'] ?? 'ريال يمني').toString();
    _symbol = (widget.config['currencySymbol'] ?? 'ر.ي').toString();
  }

  @override
  Widget build(BuildContext context) {
    final options = [
      ('ريال يمني', 'ر.ي'),
      ('ريال سعودي', 'ر.س'),
      ('دولار أمريكي', '\$'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات العملة'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'currencyName': _name,
              'currencySymbol': _symbol,
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final o in options)
            Card(
              color: AppTheme.cardDark,
              child: RadioListTile<String>(
                value: o.$1,
                groupValue: _name,
                title: Text('${o.$1} (${o.$2})'),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _name = o.$1;
                    _symbol = o.$2;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }
}
