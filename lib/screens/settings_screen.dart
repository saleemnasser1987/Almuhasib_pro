import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/app_lock_service.dart';
import '../theme/app_theme.dart';
import '../core/database/app_database.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const String _prefsKey = 'app_settings_v2';

  Map<String, dynamic> _config = {
    'storeNameAr': 'تميز سوفت لخدمات البيع الذكية',
    'storeNameEn': 'Tmyuz Soft',
    'phoneAr': '',
    'phoneEn': '',
    'addressAr': '',
    'addressEn': '',
    'invoiceNotes': '',
    'statementNotes': '',
    'commercialReg': '0',
    'driveDbFileName': '',
    'logoPath': '',
    'itemExpiryAlert': false,
    'itemMultiUnits': false,
    'itemBarcodeSearch': false,
    'itemBrands': false,
    'itemSerialNumber': false,
    'itemBatchNumber': false,
    'itemMultiWarehouses': false,
    'itemConsumerPriceInSales': false,
    'repeatItemInInvoice': false,
    'blockSaleOnZeroStock': false,
    'lowStockAlert': false,
    'bonusQtyEnabled': false,
    'showLastSalePrice': false,
    'quickSaleEnabled': false,
    'showTotalAboveInvoiceNo': false,
    'showTotalAboveKeyboard': false,
    'disableZeroStockWarning': false,
    'disableSwipeDelete': false,
    'compactTotalBox': false,
    'printLastSaleButton': false,
    'printAction': 'pdf',
    'autoPrintSales': false,
    'autoPrintPurchases': false,
    'autoPrintCustomerVouchers': false,
    'autoPrintSupplierVouchers': false,
    'showTotalQtyInInvoices': false,
    'showSellerSignature': false,
    'showCustomerContact': false,
    'showItemNotes': true,
    'showPartyBalanceInInvoices': false,
    'showAmountInWords': false,
    'printDuplicateSalesInvoice': false,
    'taxRate': '0',
    'invoicePrefix': 'INV-',
    'purchasePrefix': 'PUR-',
    'receiptPrefix': 'RCP-',
    'autoVoucherNumbering': false,
    'nextPurchaseNumber': '5000',
    'nextSalesNumber': '10000',
    'headerPrimaryColor': 0xFF0E7490,
    'headerSecondaryColor': 0xFF0F172A,
    'headerTextColor': 0xFFFFFFFF,
    'invoiceTitleColor': 0xFF0F172A,
    'companyArColor': 0xFFFFFFFF,
    'companyEnColor': 0xFFE0F2FE,
    'fillHeaderBg': true,
    'reportFont': 'Expo',
    'smsEnabled': false,
    'smsIncludeItems': false,
    'smsCashSales': false,
    'smsCreditSales': false,
    'smsInstallmentSales': false,
    'smsCashPurchases': false,
    'smsCreditPurchases': false,
    'smsCustomerVouchers': false,
    'smsSupplierVouchers': false,
    'smsEmployeeWithdrawals': false,
    'multiCashboxes': false,
    'cashboxLabel': 'الصندوق الرئيسي',
    'currencyName': 'ريال يمني',
    'currencySymbol': 'ر.ي',
    'appLabel': 'محاسبي برو',
    'labels': {
      'customers_singular': 'عميل',
      'customers_plural': 'عملاء',
      'customers_credit': 'له',
      'customers_debit': 'عليه',
      'customers_receipt': 'سند قبض',
      'customers_payment': 'سند صرف',
      'customers_balance': 'الرصيد',
      'suppliers_singular': 'مورد',
      'suppliers_plural': 'موردين',
      'suppliers_credit': 'له',
      'suppliers_debit': 'عليه',
      'suppliers_receipt': 'سند قبض',
      'suppliers_payment': 'سند صرف',
      'suppliers_balance': 'الرصيد',
      'invoices_sales_singular': 'فاتورة مبيعات',
      'invoices_sales_plural': 'فواتير المبيعات',
      'invoices_purchase_singular': 'فاتورة مشتريات',
      'invoices_purchase_plural': 'فواتير المشتريات',
      'items_singular': 'صنف',
      'items_plural': 'أصناف',
      'items_sell_price': 'سعر البيع',
      'items_buy_price': 'سعر الشراء',
      'items_qty': 'الكمية',
    },
    'lockMethod': 'بصمة الجهاز',
    'biometricLogin': false,
    'locks': {
      'settings': false,
      'sales_view': false,
      'sales_create': false,
      'sales_edit': false,
      'sales_delete': false,
      'purchases_view': false,
      'purchases_create': false,
      'purchases_edit': false,
      'purchases_delete': false,
      'customers_view': false,
      'customers_edit': false,
      'customers_delete': false,
      'suppliers_view': false,
      'suppliers_edit': false,
      'suppliers_delete': false,
      'party_voucher_add': false,
      'party_voucher_edit': false,
      'employees_view': false,
      'employees_edit': false,
      'employees_delete': false,
      'employee_voucher_add': false,
      'items_view': false,
      'items_edit': false,
      'items_delete': false,
      'cashbox_view': false,
      'expenses_view': false,
    },
    'lastBackup': 'لم يتم النسخ بعد',
    'lastAnnualClosing': 'لم يتم الإقفال بعد',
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
      final mergedLabels = {
        ...Map<String, dynamic>.from(_config['labels'] as Map),
        if (decoded['labels'] is Map) ...Map<String, dynamic>.from(decoded['labels'] as Map),
      };
      final mergedLocks = {
        ...Map<String, dynamic>.from(_config['locks'] as Map),
        if (decoded['locks'] is Map) ...Map<String, dynamic>.from(decoded['locks'] as Map),
      };
      setState(() {
        _config = {
          ..._config,
          ...decoded,
          'labels': mergedLabels,
          'locks': mergedLocks,
        };
      });
    } catch (_) {}
  }

  Future<void> _persistConfig(Map<String, dynamic> next, {String? snackMessage}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(next));
    if (!mounted) return;
    setState(() => _config = next);
    if (snackMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(snackMessage)));
    }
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
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'رمز PIN الحالي'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: const InputDecoration(hintText: 'رمز PIN الجديد (4 أرقام على الأقل)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(
                  hintText: 'تأكيد رمز PIN الجديد',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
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
    final val = ctrl.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (ok == true && val.isNotEmpty && mounted) {
      final next = {..._config, keyName: val};
      await _persistConfig(next, snackMessage: 'تم حفظ الإعدادات بنجاح');
    }
  }

  Future<void> _backupLocalSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final snapshot = {
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': _config,
      'products': await (await AppDatabase.instance.database).query('products'),
      'sales': await (await AppDatabase.instance.database).query('sales'),
      'purchases': await (await AppDatabase.instance.database).query('purchases'),
      'customers': await (await AppDatabase.instance.database).query('customers'),
      'suppliers': await (await AppDatabase.instance.database).query('suppliers'),
      'expenses': await (await AppDatabase.instance.database).query('expenses'),
    };
    await prefs.setString('local_backup_snapshot_v1', jsonEncode(snapshot));
    final nowStr = DateTime.now().toIso8601String().substring(0, 16);
    final next = {..._config, 'lastBackup': nowStr};
    await _persistConfig(
      next,
      snackMessage: 'تم حفظ نسخة احتياطية محلية. ربط Google Drive يتطلب إعداد OAuth.',
    );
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
    final next = {..._config, 'lastAnnualClosing': iso.substring(0, 16)};
    await _persistConfig(next, snackMessage: 'تم تسجيل الإقفال السنوي بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, VoidCallback)>[
      ('إعدادات الفواتير', _config['storeNameAr'].toString(), () => _openSubPage(_InvoiceSettingsPage(config: _config))),
      ('إعدادات الأصناف', 'خيارات المخزون والباركود', () => _openSubPage(_ItemsSettingsPage(config: _config))),
      ('إعدادات البيع والشراء', 'قواعد الفواتير والتنبيهات', () => _openSubPage(_SalesPurchaseSettingsPage(config: _config))),
      ('إعدادات الطباعة', 'PDF والتلقائية والتواقيع', () => _openSubPage(_PrintingSettingsPage(config: _config))),
      ('إعدادات النظام', _config['appLabel'].toString(), () => _editSimpleValue(title: 'اسم النظام', keyName: 'appLabel', hint: 'محاسبي برو')),
      ('إعدادات الضريبة', '${_config['taxRate']}%', () => _editSimpleValue(title: 'نسبة الضريبة (%)', keyName: 'taxRate', hint: '0', keyboardType: TextInputType.number)),
      ('ترقيم السندات والفواتير', 'مبيعات ${_config['nextSalesNumber']} / مشتريات ${_config['nextPurchaseNumber']}', () => _openSubPage(_NumberingSettingsPage(config: _config))),
      ('تنسيق التقارير', 'خط ${_config['reportFont']} / A4', () => _openSubPage(_ReportFormatSettingsPage(config: _config))),
      ('إرسال الإشعارات النصية', _config['smsEnabled'] == true ? 'مفعّل' : 'متوقف', () => _openSubPage(_SmsNotificationsPage(config: _config))),
      ('إعدادات الصناديق', _config['multiCashboxes'] == true ? 'متعددة' : _config['cashboxLabel'].toString(), () => _openSubPage(_CashboxSettingsPage(config: _config))),
      ('إعدادات العملة', '${_config['currencyName']} (${_config['currencySymbol']})', () => _openSubPage(_CurrencySettingsPage(config: _config))),
      ('تخصيص مسميات النظام', 'العملاء والموردين والفواتير', () => _openSubPage(_LabelsCustomizationPage(config: _config))),
      ('الشاشات والخصائص المراد قفلها', _config['lockMethod'].toString(), () => _openSubPage(_ScreenLocksPage(config: _config))),
      ('تغيير رمز PIN', 'تحديث رمز الحماية الافتراضي 1234', _changePinDialog),
      ('نسخة احتياطية محلية', _config['lastBackup'].toString(), _backupLocalSnapshot),
      ('الإقفال السنوي', _config['lastAnnualClosing'].toString(), _annualClosing),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => ListTile(
          tileColor: AppTheme.cardDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(items[i].$1, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(items[i].$2, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          trailing: const Icon(Icons.chevron_left),
          onTap: items[i].$3,
        ),
      ),
    );
  }
}

class _SwitchTileCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchTileCard({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.cyanAccent,
        activeTrackColor: AppTheme.accentBlue,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final TextInputType keyboardType;

  const _LabeledField({
    required this.label,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            style: const TextStyle(color: Colors.black87),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: hint,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _InvoiceSettingsPage({required this.config});

  @override
  State<_InvoiceSettingsPage> createState() => _InvoiceSettingsPageState();
}

class _InvoiceSettingsPageState extends State<_InvoiceSettingsPage> {
  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late final TextEditingController _phoneAr;
  late final TextEditingController _phoneEn;
  late final TextEditingController _addrAr;
  late final TextEditingController _addrEn;
  late final TextEditingController _invNotes;
  late final TextEditingController _stmtNotes;
  late final TextEditingController _regNo;
  late final TextEditingController _driveFile;

  @override
  void initState() {
    super.initState();
    final c = widget.config;
    _nameAr = TextEditingController(text: (c['storeNameAr'] ?? '').toString());
    _nameEn = TextEditingController(text: (c['storeNameEn'] ?? '').toString());
    _phoneAr = TextEditingController(text: (c['phoneAr'] ?? '').toString());
    _phoneEn = TextEditingController(text: (c['phoneEn'] ?? '').toString());
    _addrAr = TextEditingController(text: (c['addressAr'] ?? '').toString());
    _addrEn = TextEditingController(text: (c['addressEn'] ?? '').toString());
    _invNotes = TextEditingController(text: (c['invoiceNotes'] ?? '').toString());
    _stmtNotes = TextEditingController(text: (c['statementNotes'] ?? '').toString());
    _regNo = TextEditingController(text: (c['commercialReg'] ?? '0').toString());
    _driveFile = TextEditingController(text: (c['driveDbFileName'] ?? '').toString());
  }

  @override
  void dispose() {
    for (final c in [_nameAr, _nameEn, _phoneAr, _phoneEn, _addrAr, _addrEn, _invNotes, _stmtNotes, _regNo, _driveFile]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final next = {
      ...widget.config,
      'storeNameAr': _nameAr.text.trim(),
      'storeNameEn': _nameEn.text.trim(),
      'phoneAr': _phoneAr.text.trim(),
      'phoneEn': _phoneEn.text.trim(),
      'addressAr': _addrAr.text.trim(),
      'addressEn': _addrEn.text.trim(),
      'invoiceNotes': _invNotes.text.trim(),
      'statementNotes': _stmtNotes.text.trim(),
      'commercialReg': _regNo.text.trim(),
      'driveDbFileName': _driveFile.text.trim(),
    };
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الفواتير')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(18)),
            child: const Column(
              children: [
                Text('إضافة شعار الشركة', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 10),
                Icon(Icons.image, size: 54, color: Colors.cyanAccent),
              ],
            ),
          ),
          _LabeledField(label: 'اسم الشركة الذي يظهر في الفواتير', controller: _nameAr),
          _LabeledField(label: 'اسم الشركة باللغة الانجليزية', controller: _nameEn),
          _LabeledField(label: 'رقم الهاتف بالعربية', controller: _phoneAr, keyboardType: TextInputType.phone),
          _LabeledField(label: 'رقم الهاتف باللغة الانجليزية', controller: _phoneEn, hint: 'يمكن إضافة عدة أرقام بسطر جديد', maxLines: 2),
          _LabeledField(label: 'عنوان الشركة', controller: _addrAr),
          _LabeledField(label: 'عنوان الشركة باللغة الانجليزية', controller: _addrEn),
          _LabeledField(label: 'ملاحظات تكتب آخر الفاتورة', controller: _invNotes, maxLines: 2),
          _LabeledField(label: 'ملاحظات تكتب آخر كشف الحساب للعملاء والموردين', controller: _stmtNotes, maxLines: 2),
          _LabeledField(label: 'رقم السجل التجاري', controller: _regNo, keyboardType: TextInputType.number),
          _LabeledField(label: 'اسم الملف المخصص لقاعدة البيانات على درايف', controller: _driveFile, hint: 'مثال: شركة تميز سوفت فرع عدن'),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              onPressed: _save,
              child: const Text('حفظ البيانات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemsSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _ItemsSettingsPage({required this.config});

  @override
  State<_ItemsSettingsPage> createState() => _ItemsSettingsPageState();
}

class _ItemsSettingsPageState extends State<_ItemsSettingsPage> {
  late Map<String, dynamic> _c;

  @override
  void initState() {
    super.initState();
    _c = {...widget.config};
  }

  void _toggle(String key, bool v) => setState(() => _c[key] = v);

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('itemExpiryAlert', 'انتهاء الأصناف', 'للتنبيه عند قرب إنتهاء تاريخ الأصناف'),
      ('itemMultiUnits', 'وحدات الأصناف', 'لإدخال الصنف بأكثر من وحده'),
      ('itemBarcodeSearch', 'باركود الأصناف', 'للبحث عن الأصناف بواسطة الباركود'),
      ('itemBrands', 'اسماء شركات الأصناف', 'لإضافة اسماء شركات/موردين الأصناف'),
      ('itemSerialNumber', 'الرقم التسلسلي للأصناف', 'لتسجيل الرقم التسلسلي لكل صنف عند البيع والشراء'),
      ('itemBatchNumber', 'رقم التشغيلة للأصناف', 'لإضافة حقل رقم التشغيلة للأصناف'),
      ('itemMultiWarehouses', 'تعدد المخازن', 'لإضافة أكثر من مخزن للأصناف'),
      ('itemConsumerPriceInSales', 'تفعيل سعر المستهلك بفواتير المبيعات', 'لعرض سعر بيع مقترح للمستهلك النهائي بجانب سعر البيع'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الأصناف'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, _c), child: const Text('حفظ', style: TextStyle(color: Colors.white)))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final r in rows)
            _SwitchTileCard(title: r.$2, subtitle: r.$3, value: _c[r.$1] == true, onChanged: (v) => _toggle(r.$1, v)),
        ],
      ),
    );
  }
}

class _SalesPurchaseSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _SalesPurchaseSettingsPage({required this.config});

  @override
  State<_SalesPurchaseSettingsPage> createState() => _SalesPurchaseSettingsPageState();
}

class _SalesPurchaseSettingsPageState extends State<_SalesPurchaseSettingsPage> {
  late Map<String, dynamic> _c;

  @override
  void initState() {
    super.initState();
    _c = {...widget.config};
  }

  void _toggle(String key, bool v) => setState(() => _c[key] = v);

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('repeatItemInInvoice', 'تكرار الصنف في الفاتورة', 'لتكرار الصنف في الفاتورة في حال وجوده مسبقا'),
      ('blockSaleOnZeroStock', 'منع البيع عند نفاد الكمية', 'منع إضافة الصنف إلى فاتورة المبيعات عند نفاد الكمية'),
      ('lowStockAlert', 'تنبيه الحد الأدنى للمخزون', 'إشعار عند وصول الكمية للحد الأدنى بعد البيع أو الإخراج'),
      ('bonusQtyEnabled', 'الكميات المجانية (البونص)', 'السماح ببيع وشراء الكميات المجانية للأصناف'),
      ('showLastSalePrice', 'عرض آخر سعر بيع للعميل', 'لعرض آخر سعر بيع للصنف في شاشة إنشاء فاتورة مبيعات'),
      ('quickSaleEnabled', 'تفعيل البيع السريع', 'لإضافة خيار البيع النقدي السريع في فاتورة المبيعات'),
      ('showTotalAboveInvoiceNo', 'إظهار إجمالي الفاتورة أعلى الصفحة', 'لعرض الإجمالي في شاشة فاتورة المبيعات فوق رقم الفاتورة'),
      ('showTotalAboveKeyboard', 'إظهار مربع الإجمالي أعلى لوحة المفاتيح', 'لعرض مربع الإجمالي في شاشة الفاتورة عند البحث عن صنف'),
      ('disableZeroStockWarning', 'منع التنبيه بنفاد كمية الصنف', 'لمنع ظهور التنبيه عند نفاد كمية الصنف في فاتورة المبيعات'),
      ('disableSwipeDelete', 'منع حذف الصنف بالسحب', 'لمنع حذف الصنف عن طريق السحب داخل الفواتير'),
      ('compactTotalBox', 'تصغير مربع الإجمالي بشاشة الفاتورة', 'لتقليل عرض العناصر داخل مربع إتمام الفاتورة'),
      ('printLastSaleButton', 'طباعة آخر فاتورة مبيعات', 'لعرض زر لطباعة آخر فاتورة مبيعات من شاشة المبيعات'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات البيع والشراء'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, _c), child: const Text('حفظ', style: TextStyle(color: Colors.white)))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final r in rows)
            _SwitchTileCard(title: r.$2, subtitle: r.$3, value: _c[r.$1] == true, onChanged: (v) => _toggle(r.$1, v)),
        ],
      ),
    );
  }
}

class _PrintingSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _PrintingSettingsPage({required this.config});

  @override
  State<_PrintingSettingsPage> createState() => _PrintingSettingsPageState();
}

class _PrintingSettingsPageState extends State<_PrintingSettingsPage> {
  late Map<String, dynamic> _c;

  @override
  void initState() {
    super.initState();
    _c = {...widget.config};
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('autoPrintSales', 'طباعة فواتير البيع تلقائياً', 'لطباعة الفواتير بعد عملية البيع تلقائياً'),
      ('autoPrintPurchases', 'طباعة فواتير الشراء تلقائياً', 'لطباعة الفواتير بعد عملية الشراء تلقائياً'),
      ('autoPrintCustomerVouchers', 'طباعة سندات العملاء تلقائياً', 'لطباعة السندات بعد كل عملية'),
      ('autoPrintSupplierVouchers', 'طباعة سندات الموردين تلقائياً', 'لطباعة السندات بعد كل عملية'),
      ('showTotalQtyInInvoices', 'عرض إجمالي الكمية بالفواتير', 'لعرض إجمالي الكمية للأصناف في فواتير المبيعات/المشتريات'),
      ('showSellerSignature', 'عرض توقيع البائع بالفاتورة', 'لإظهار خيار توقيع البائع والمستلم في فواتير المبيعات'),
      ('showCustomerContact', 'عرض عنوان وهاتف العميل', 'لعرض عنوان وهاتف العميل في فواتير المبيعات'),
      ('showItemNotes', 'عرض ملاحظات الصنف', 'في فواتير المبيعات/فواتير المشتريات A4 وExcel'),
      ('showPartyBalanceInInvoices', 'عرض الرصيد في الفواتير', 'لعرض رصيد العميل/المورد في الفواتير'),
      ('showAmountInWords', 'عرض المبلغ كتابةً على الفواتير', 'لعرض إجمالي المبلغ بالحروف أسفل الفاتورة A4'),
      ('printDuplicateSalesInvoice', 'طباعة فاتورتين مبيعات', 'عند التفعيل سيتم طباعة فاتورتين مبيعات مكررة'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الطباعة'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, _c), child: const Text('حفظ', style: TextStyle(color: Colors.white)))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('اختر الإجراء المطلوب للمستندات', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('سيتم إنشاء المستند وفتحه كملف PDF', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                DropdownButton<String>(
                  value: (_c['printAction'] ?? 'pdf').toString(),
                  dropdownColor: AppTheme.bgDark,
                  items: const [
                    DropdownMenuItem(value: 'pdf', child: Text('فتح كملف PDF')),
                    DropdownMenuItem(value: 'direct', child: Text('طباعة مباشرة')),
                    DropdownMenuItem(value: 'share', child: Text('مشاركة')),
                  ],
                  onChanged: (v) => setState(() => _c['printAction'] = v ?? 'pdf'),
                ),
              ],
            ),
          ),
          for (final r in rows)
            _SwitchTileCard(title: r.$2, subtitle: r.$3, value: _c[r.$1] == true, onChanged: (v) => setState(() => _c[r.$1] = v)),
        ],
      ),
    );
  }
}

class _NumberingSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _NumberingSettingsPage({required this.config});

  @override
  State<_NumberingSettingsPage> createState() => _NumberingSettingsPageState();
}

class _NumberingSettingsPageState extends State<_NumberingSettingsPage> {
  late bool _autoVoucher;
  late final TextEditingController _purNo;
  late final TextEditingController _salesNo;
  late final TextEditingController _rcpPrefix;

  @override
  void initState() {
    super.initState();
    _autoVoucher = widget.config['autoVoucherNumbering'] == true;
    _purNo = TextEditingController(text: (widget.config['nextPurchaseNumber'] ?? '5000').toString());
    _salesNo = TextEditingController(text: (widget.config['nextSalesNumber'] ?? '10000').toString());
    _rcpPrefix = TextEditingController(text: (widget.config['receiptPrefix'] ?? 'RCP-').toString());
  }

  @override
  void dispose() {
    _purNo.dispose();
    _salesNo.dispose();
    _rcpPrefix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات ترقيم السندات والفواتير'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context, {
                ...widget.config,
                'autoVoucherNumbering': _autoVoucher,
                'nextPurchaseNumber': _purNo.text.trim().isEmpty ? '5000' : _purNo.text.trim(),
                'nextSalesNumber': _salesNo.text.trim().isEmpty ? '10000' : _salesNo.text.trim(),
                'receiptPrefix': _rcpPrefix.text.trim().isEmpty ? 'RCP-' : _rcpPrefix.text.trim(),
              });
            },
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SwitchTileCard(
            title: 'ترقيم سندات القبض والصرف تلقائياً',
            subtitle: 'لزيادة أرقام السندات للعملاء والموردين بشكل تلقائي بعد كل عملية',
            value: _autoVoucher,
            onChanged: (v) => setState(() => _autoVoucher = v),
          ),
          _LabeledField(label: 'بادئة السندات', controller: _rcpPrefix),
          _LabeledField(label: 'رقم فاتورة المشتريات', controller: _purNo, keyboardType: TextInputType.number),
          _LabeledField(label: 'رقم فاتورة المبيعات', controller: _salesNo, keyboardType: TextInputType.number),
        ],
      ),
    );
  }
}

class _ReportFormatSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _ReportFormatSettingsPage({required this.config});

  @override
  State<_ReportFormatSettingsPage> createState() => _ReportFormatSettingsPageState();
}

class _ReportFormatSettingsPageState extends State<_ReportFormatSettingsPage> {
  late Map<String, dynamic> _c;
  final List<int> _palette = [0xFF0E7490, 0xFF0F172A, 0xFF1E3A8A, 0xFF047857, 0xFFB45309, 0xFFFFFFFF];

  @override
  void initState() {
    super.initState();
    _c = {...widget.config};
  }

  Widget _colorPickerRow(String label, String key) {
    final cur = (_c[key] as int?) ?? 0xFF0E7490;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          for (final col in _palette)
            GestureDetector(
              onTap: () => setState(() => _c[key] = col),
              child: Container(
                margin: const EdgeInsets.only(left: 6),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Color(col),
                  shape: BoxShape.circle,
                  border: Border.all(color: cur == col ? Colors.amberAccent : Colors.white30, width: cur == col ? 2.5 : 1),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Color((_c['headerPrimaryColor'] as int?) ?? 0xFF0E7490);
    return Scaffold(
      appBar: AppBar(
        title: const Text('تغيير تنسيق التقارير'),
        actions: [
          IconButton(
            icon: const Icon(Icons.restore),
            onPressed: () => setState(() {
              _c['headerPrimaryColor'] = 0xFF0E7490;
              _c['headerSecondaryColor'] = 0xFF0F172A;
              _c['fillHeaderBg'] = true;
              _c['reportFont'] = 'Expo';
            }),
          ),
          TextButton(onPressed: () => Navigator.pop(context, _c), child: const Text('حفظ', style: TextStyle(color: Colors.white))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                _colorPickerRow('لون الترويسة الأساسي', 'headerPrimaryColor'),
                _colorPickerRow('لون الترويسة الفرعي', 'headerSecondaryColor'),
                _SwitchTileCard(
                  title: 'تعبئة عنوان الترويسة',
                  value: _c['fillHeaderBg'] == true,
                  onChanged: (v) => setState(() => _c['fillHeaderBg'] = v),
                ),
                Row(
                  children: [
                    const Expanded(child: Text('نوع الخط لتقارير A4', style: TextStyle(fontWeight: FontWeight.bold))),
                    DropdownButton<String>(
                      value: (_c['reportFont'] ?? 'Expo').toString(),
                      dropdownColor: AppTheme.bgDark,
                      items: const [
                        DropdownMenuItem(value: 'Expo', child: Text('Expo')),
                        DropdownMenuItem(value: 'Cairo', child: Text('Cairo')),
                      ],
                      onChanged: (v) => setState(() => _c['reportFont'] = v ?? 'Expo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _c['fillHeaderBg'] == true ? primary : Colors.transparent,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text((_c['storeNameEn'] ?? 'Tmyuz Soft').toString(), style: TextStyle(color: _c['fillHeaderBg'] == true ? Colors.white : primary, fontWeight: FontWeight.bold)),
                      Text((_c['storeNameAr'] ?? 'تميز سوفت').toString(), style: TextStyle(color: _c['fillHeaderBg'] == true ? Colors.white : primary, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('معاينة ترويسة الفاتورة / التقرير', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SmsNotificationsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _SmsNotificationsPage({required this.config});

  @override
  State<_SmsNotificationsPage> createState() => _SmsNotificationsPageState();
}

class _SmsNotificationsPageState extends State<_SmsNotificationsPage> {
  late Map<String, dynamic> _c;

  @override
  void initState() {
    super.initState();
    _c = {...widget.config};
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('smsEnabled', 'تفعيل الإشعارات النصية / واتساب', 'إرسال إشعار للعملاء والموردين عند كل عملية'),
      ('smsIncludeItems', 'تضمين بيانات الأصناف في الإشعار', 'لإضافة أسماء الأصناف في الإشعار عند إرسال الفاتورة'),
      ('smsCashSales', 'إشعارات بفواتير المبيعات النقدية', 'لإرسال إشعار للعميل بفاتورة البيع النقدية'),
      ('smsCreditSales', 'إشعارات بفواتير المبيعات الآجلة', 'لإرسال إشعار للعميل بفاتورة البيع الآجلة'),
      ('smsInstallmentSales', 'إشعارات بفواتير مبيعات التقسيط', 'لإرسال إشعار للعميل بفاتورة البيع بالتقسيط'),
      ('smsCashPurchases', 'إشعارات بفواتير المشتريات النقدية', 'لإرسال إشعار للمورد بفاتورة الشراء النقدية'),
      ('smsCreditPurchases', 'إشعارات بفواتير المشتريات الآجلة', 'لإرسال إشعار للمورد بفاتورة الشراء الآجلة'),
      ('smsCustomerVouchers', 'إرسال إشعارات بسندات العملاء', 'لإرسال إشعار للعميل عند عمل سند قبض أو صرف'),
      ('smsSupplierVouchers', 'إرسال إشعارات بسندات الموردين', 'لإرسال إشعار للمورد عند عمل سند قبض أو صرف'),
      ('smsEmployeeWithdrawals', 'إرسال إشعارات بسحبيات الموظف', 'لإرسال إشعار للموظف عند عملية سحب مبلغ'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('إرسال الإشعارات برسائل نصية'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, _c), child: const Text('حفظ', style: TextStyle(color: Colors.white)))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: AppTheme.accentBlue.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(16)),
            child: const Text(
              'يمكن إرسال إشعارات للعملاء والموردين برسالة SMS أو عبر الواتساب عند كل عملية وتتمثل بإجمالي الفاتورة/السند والرصيد الحالي.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          for (final r in rows)
            _SwitchTileCard(title: r.$2, subtitle: r.$3, value: _c[r.$1] == true, onChanged: (v) => setState(() => _c[r.$1] = v)),
        ],
      ),
    );
  }
}

class _CashboxSettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _CashboxSettingsPage({required this.config});

  @override
  State<_CashboxSettingsPage> createState() => _CashboxSettingsPageState();
}

class _CashboxSettingsPageState extends State<_CashboxSettingsPage> {
  late bool _multi;
  late final TextEditingController _label;

  @override
  void initState() {
    super.initState();
    _multi = widget.config['multiCashboxes'] == true;
    _label = TextEditingController(text: (widget.config['cashboxLabel'] ?? 'الصندوق الرئيسي').toString());
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الصناديق والبنوك'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'multiCashboxes': _multi,
              'cashboxLabel': _label.text.trim().isEmpty ? 'الصندوق الرئيسي' : _label.text.trim(),
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SwitchTileCard(
            title: 'تفعيل تعدد الصناديق والبنوك',
            subtitle: 'لإضافة أكثر من صندوق أو بنك',
            value: _multi,
            onChanged: (v) => setState(() => _multi = v),
          ),
          _LabeledField(label: 'اسم الصندوق الافتراضي', controller: _label),
        ],
      ),
    );
  }
}

class _CurrencySettingsPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _CurrencySettingsPage({required this.config});

  @override
  State<_CurrencySettingsPage> createState() => _CurrencySettingsPageState();
}

class _CurrencySettingsPageState extends State<_CurrencySettingsPage> {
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
              'currency': _symbol,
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

class _LabelsCustomizationPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _LabelsCustomizationPage({required this.config});

  @override
  State<_LabelsCustomizationPage> createState() => _LabelsCustomizationPageState();
}

class _LabelsCustomizationPageState extends State<_LabelsCustomizationPage> {
  late final Map<String, TextEditingController> _ctrls;

  @override
  void initState() {
    super.initState();
    final labels = Map<String, dynamic>.from(widget.config['labels'] as Map? ?? {});
    final keys = [
      'customers_singular', 'customers_plural', 'customers_credit', 'customers_debit',
      'customers_receipt', 'customers_payment', 'customers_balance',
      'suppliers_singular', 'suppliers_plural', 'suppliers_credit', 'suppliers_debit',
      'suppliers_receipt', 'suppliers_payment', 'suppliers_balance',
      'invoices_sales_singular', 'invoices_sales_plural', 'invoices_purchase_singular', 'invoices_purchase_plural',
      'items_singular', 'items_plural', 'items_sell_price', 'items_buy_price', 'items_qty',
    ];
    _ctrls = {for (final k in keys) k: TextEditingController(text: (labels[k] ?? '').toString())};
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget section(String title, List<(String, String)> fields) {
      return ExpansionTile(
        collapsedBackgroundColor: AppTheme.cardDark,
        backgroundColor: AppTheme.cardDark,
        initiallyExpanded: true,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                for (final f in fields) _LabeledField(label: f.$2, controller: _ctrls[f.$1]!),
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('تخصيص مسميات النظام')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          section('العملاء', [
            ('customers_singular', 'مفرد'),
            ('customers_plural', 'جمع'),
            ('customers_credit', 'خانة له'),
            ('customers_debit', 'خانة عليه'),
            ('customers_receipt', 'سند القبض'),
            ('customers_payment', 'سند الصرف'),
            ('customers_balance', 'الرصيد'),
          ]),
          const SizedBox(height: 10),
          section('الموردين', [
            ('suppliers_singular', 'مفرد'),
            ('suppliers_plural', 'جمع'),
            ('suppliers_credit', 'خانة له'),
            ('suppliers_debit', 'خانة عليه'),
            ('suppliers_receipt', 'سند القبض'),
            ('suppliers_payment', 'سند الصرف'),
            ('suppliers_balance', 'الرصيد'),
          ]),
          const SizedBox(height: 10),
          section('الفواتير', [
            ('invoices_sales_singular', 'فاتورة مبيعات'),
            ('invoices_sales_plural', 'فواتير المبيعات'),
            ('invoices_purchase_singular', 'فاتورة مشتريات'),
            ('invoices_purchase_plural', 'فواتير المشتريات'),
          ]),
          const SizedBox(height: 10),
          section('الأصناف', [
            ('items_singular', 'مفرد'),
            ('items_plural', 'جمع'),
            ('items_sell_price', 'سعر البيع'),
            ('items_buy_price', 'سعر الشراء'),
            ('items_qty', 'الكمية'),
          ]),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
            onPressed: () {
              final nextLabels = {for (final e in _ctrls.entries) e.key: e.value.text.trim()};
              Navigator.pop(context, {...widget.config, 'labels': nextLabels});
            },
            child: const Text('حفظ التغييرات', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _ScreenLocksPage extends StatefulWidget {
  final Map<String, dynamic> config;
  const _ScreenLocksPage({required this.config});

  @override
  State<_ScreenLocksPage> createState() => _ScreenLocksPageState();
}

class _ScreenLocksPageState extends State<_ScreenLocksPage> {
  late String _method;
  late bool _bioLogin;
  late Map<String, bool> _locks;

  @override
  void initState() {
    super.initState();
    _method = (widget.config['lockMethod'] ?? 'بصمة الجهاز').toString();
    _bioLogin = widget.config['biometricLogin'] == true;
    final raw = Map<String, dynamic>.from(widget.config['locks'] as Map? ?? {});
    _locks = {for (final e in raw.entries) e.key: e.value == true};
  }

  @override
  Widget build(BuildContext context) {
    final entries = [
      ('settings', 'شاشة الإعدادات'),
      ('sales_view', 'عرض فواتير المبيعات'),
      ('sales_create', 'إنشاء فاتورة مبيعات'),
      ('sales_edit', 'تعديل فواتير المبيعات'),
      ('sales_delete', 'مسح فواتير المبيعات'),
      ('purchases_view', 'عرض فواتير المشتريات'),
      ('purchases_create', 'إنشاء فاتورة مشتريات'),
      ('purchases_edit', 'تعديل فواتير المشتريات'),
      ('purchases_delete', 'مسح فواتير المشتريات'),
      ('customers_view', 'عرض العملاء'),
      ('customers_edit', 'إضافة وتعديل العملاء'),
      ('customers_delete', 'حذف العملاء'),
      ('suppliers_view', 'عرض الموردين'),
      ('suppliers_edit', 'إضافة وتعديل الموردين'),
      ('suppliers_delete', 'حذف الموردين'),
      ('party_voucher_add', 'إضافة سندات العملاء والموردين'),
      ('party_voucher_edit', 'حذف/تعديل سندات العملاء والموردين'),
      ('employees_view', 'عرض الموظفين'),
      ('employees_edit', 'إضافة وتعديل الموظفين'),
      ('employees_delete', 'حذف الموظفين'),
      ('employee_voucher_add', 'إنشاء سندات للموظفين'),
      ('items_view', 'عرض الأصناف'),
      ('items_edit', 'إضافة وتعديل الأصناف'),
      ('items_delete', 'حذف الأصناف'),
      ('cashbox_view', 'عرض الصندوق وتقريره'),
      ('expenses_view', 'عرض المصروفات'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('الشاشات والخصائص المراد قفلها'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              ...widget.config,
              'lockMethod': _method,
              'biometricLogin': _bioLogin,
              'locks': _locks,
            }),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                const Expanded(child: Text('اختر طريقة الإقفال', style: TextStyle(fontWeight: FontWeight.bold))),
                DropdownButton<String>(
                  value: _method,
                  dropdownColor: AppTheme.bgDark,
                  items: const [
                    DropdownMenuItem(value: 'بصمة الجهاز', child: Text('بصمة الجهاز')),
                    DropdownMenuItem(value: 'رمز PIN', child: Text('رمز PIN')),
                  ],
                  onChanged: (v) => setState(() => _method = v ?? 'بصمة الجهاز'),
                ),
              ],
            ),
          ),
          _SwitchTileCard(
            title: 'تفعيل الدخول للنظام بالبصمة',
            value: _bioLogin,
            onChanged: (v) => setState(() => _bioLogin = v),
          ),
          for (final e in entries)
            _SwitchTileCard(
              title: e.$2,
              value: _locks[e.$1] == true,
              onChanged: (v) => setState(() => _locks[e.$1] = v),
            ),
        ],
      ),
    );
  }
}
