import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../services/local_db.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const String _prefsKey = 'app_settings_v1';

  Map<String, dynamic> _config = {
    'storeName': 'AlmuhasibPro',
    'currency': 'ر.ي',
    'taxRate': '0',
    'invoicePrefix': 'INV-',
    'receiptPrefix': 'RCP-',
    'printFooter': 'شكراً لتعاملكم معنا',
    'barcodeFormat': 'CODE128',
    'smsEnabled': false,
    'cashboxLabel': 'الصندوق الرئيسي',
    'appLabel': 'محاسبي برو',
    'adminPin': '1234',
    'lastBackup': 'لم يتم النسخ بعد',
  };

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (!mounted) return;
      setState(() => _config = {..._config, ...decoded});
    } catch (_) {}
  }

  Future<void> _saveConfig() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(_config));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ الإعدادات بنجاح')),
    );
  }

  Future<void> _editFieldDialog({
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
          style: const TextStyle(color: Colors.black87),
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
    final value = ctrl.text.trim();
    ctrl.dispose();
    if (ok == true && value.isNotEmpty) {
      if (!mounted) return;
      setState(() => _config[keyName] = value);
      await _saveConfig();
    }
  }

  Future<void> _handleSettingTap(int index) async {
    switch (index) {
      case 0:
        await _editFieldDialog(title: 'إعدادات الفواتير (اسم المتجر)', keyName: 'storeName', hint: 'اسم المتجر أو الشركة');
        break;
      case 1:
        await _editFieldDialog(title: 'إعدادات الأصناف (تنسيق الباركود)', keyName: 'barcodeFormat', hint: 'CODE128 أو EAN13');
        break;
      case 2:
        await _editFieldDialog(title: 'إعدادات البيع والشراء (بادئة الفاتورة)', keyName: 'invoicePrefix', hint: 'مثال: INV-');
        break;
      case 3:
        await _editFieldDialog(title: 'إعدادات الطباعة (تذييل الفاتورة)', keyName: 'printFooter', hint: 'عبارة الشكر أسفل الفاتورة');
        break;
      case 4:
        await _editFieldDialog(title: 'إعدادات توليد الباركود', keyName: 'barcodeFormat', hint: 'CODE128');
        break;
      case 5:
        await _editFieldDialog(title: 'إعدادات النظام (اسم المنشأة)', keyName: 'storeName', hint: 'اسم المنشأة');
        break;
      case 6:
        await _editFieldDialog(
          title: 'إعدادات الضريبة (%)',
          keyName: 'taxRate',
          hint: 'مثال: 15 أو 0',
          keyboardType: TextInputType.number,
        );
        break;
      case 7:
        await _editFieldDialog(title: 'ترقيم السندات والفواتير', keyName: 'receiptPrefix', hint: 'مثال: RCP-');
        break;
      case 8:
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تنسيق التقارير مضبوط على A4 وخط Cairo RTL')),
        );
        break;
      case 9:
        final current = _config['smsEnabled'] == true;
        setState(() => _config['smsEnabled'] = !current);
        await _saveConfig();
        break;
      case 10:
        await _editFieldDialog(title: 'إعدادات الصناديق والبنوك', keyName: 'cashboxLabel', hint: 'الصندوق الرئيسي');
        break;
      case 11:
        await _editFieldDialog(title: 'إعدادات العملة', keyName: 'currency', hint: 'ر.ي');
        break;
      case 12:
        await _editFieldDialog(title: 'تعديل مسميات النظام', keyName: 'appLabel', hint: 'محاسبي برو');
        break;
      case 13:
        await _editFieldDialog(
          title: 'إدارة الأمان والصلاحيات (رمز PIN)',
          keyName: 'adminPin',
          hint: 'أدخل رمز PIN الجديد',
          keyboardType: TextInputType.number,
        );
        break;
      case 14:
        final prefs = await SharedPreferences.getInstance();
        final snapshot = {
          'exportedAt': DateTime.now().toIso8601String(),
          'settings': _config,
          'products': await LocalDB.getProducts(),
          'sales': await LocalDB.getSales(),
          'purchases': await LocalDB.getPurchases(),
          'customers': await LocalDB.getCustomers(),
          'suppliers': await LocalDB.getSuppliers(),
          'expenses': await LocalDB.getExpenses(),
        };
        await prefs.setString('local_backup_snapshot_v1', jsonEncode(snapshot));
        if (!mounted) return;
        setState(() => _config['lastBackup'] = DateTime.now().toIso8601String().substring(0, 16));
        await _saveConfig();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ نسخة احتياطية محلية. ربط Google Drive يتطلب إعداد OAuth.')),
        );
        break;
      case 15:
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
        if (ok == true) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('last_annual_closing', DateTime.now().toIso8601String());
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تسجيل الإقفال السنوي بنجاح')),
          );
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = [
      ('إعدادات الفواتير', _config['storeName'].toString()),
      ('إعدادات الأصناف', _config['barcodeFormat'].toString()),
      ('إعدادات البيع والشراء', _config['invoicePrefix'].toString()),
      ('إعدادات الطباعة', _config['printFooter'].toString()),
      ('إعدادات توليد الباركود', _config['barcodeFormat'].toString()),
      ('إعدادات النظام', _config['appLabel'].toString()),
      ('إعدادات الضريبة', '${_config['taxRate']}%'),
      ('ترقيم السندات والفواتير', _config['receiptPrefix'].toString()),
      ('تنسيق التقارير', 'A4 / Cairo'),
      ('إرسال الإشعارات النصية', _config['smsEnabled'] == true ? 'مفعّل' : 'متوقف'),
      ('إعدادات الصناديق والبنوك', _config['cashboxLabel'].toString()),
      ('إعدادات العملة', _config['currency'].toString()),
      ('تعديل مسميات النظام', _config['appLabel'].toString()),
      ('إدارة الأمان والصلاحيات', 'PIN مضبوط'),
      ('تخزين واستعادة البيانات (Google Drive)', _config['lastBackup'].toString()),
      ('الإقفال السنوي', 'تسجيل إقفال'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: settings.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => ListTile(
          tileColor: AppTheme.cardDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(settings[i].$1),
          subtitle: Text(settings[i].$2, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _handleSettingTap(i),
        ),
      ),
    );
  }
}
