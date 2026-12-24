import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final String languageCode;
  final ThemeMode themeMode;
  final String storeNameAr;
  final String storeNameEn;
  final String currencyName;
  final String currencySymbol;
  final String appLabel;
  final double taxRate;
  final String invoicePrefix;
  final String purchasePrefix;
  final String receiptPrefix;
  final String nextSalesNumber;
  final String nextPurchaseNumber;
  final String printAction;
  final bool autoPrintSales;
  final bool autoPrintPurchases;
  final bool blockSaleOnZeroStock;
  final bool lowStockAlert;
  final bool showPartyBalanceInInvoices;
  final bool biometricLogin;
  final String lockMethod;
  final String lastBackup;
  final String lastAnnualClosing;
  final Map<String, dynamic> raw;

  const AppSettings({
    this.languageCode = 'ar',
    this.themeMode = ThemeMode.dark,
    this.storeNameAr = 'تميز سوفت لخدمات البيع الذكية',
    this.storeNameEn = 'Tmyuz Soft',
    this.currencyName = 'ريال يمني',
    this.currencySymbol = 'ر.ي',
    this.appLabel = 'محاسبي برو',
    this.taxRate = 0,
    this.invoicePrefix = 'INV-',
    this.purchasePrefix = 'PUR-',
    this.receiptPrefix = 'RCP-',
    this.nextSalesNumber = '10000',
    this.nextPurchaseNumber = '5000',
    this.printAction = 'pdf',
    this.autoPrintSales = false,
    this.autoPrintPurchases = false,
    this.blockSaleOnZeroStock = false,
    this.lowStockAlert = false,
    this.showPartyBalanceInInvoices = false,
    this.biometricLogin = false,
    this.lockMethod = 'رمز PIN',
    this.lastBackup = 'لم يتم النسخ بعد',
    this.lastAnnualClosing = 'لم يتم الإقفال بعد',
    this.raw = const {},
  });

  Locale get locale =>
      languageCode == 'en' ? const Locale('en', 'US') : const Locale('ar', 'YE');

  factory AppSettings.defaults() => AppSettings(
        raw: {
          'languageCode': 'ar',
          'themeMode': 'dark',
          'storeNameAr': 'تميز سوفت لخدمات البيع الذكية',
          'storeNameEn': 'Tmyuz Soft',
          'currencyName': 'ريال يمني',
          'currencySymbol': 'ر.ي',
          'appLabel': 'محاسبي برو',
          'taxRate': '0',
          'invoicePrefix': 'INV-',
          'purchasePrefix': 'PUR-',
          'receiptPrefix': 'RCP-',
          'nextSalesNumber': '10000',
          'nextPurchaseNumber': '5000',
          'printAction': 'pdf',
          'autoPrintSales': false,
          'autoPrintPurchases': false,
          'blockSaleOnZeroStock': false,
          'lowStockAlert': false,
          'showPartyBalanceInInvoices': false,
          'biometricLogin': false,
          'lockMethod': 'رمز PIN',
          'lastBackup': 'لم يتم النسخ بعد',
          'lastAnnualClosing': 'لم يتم الإقفال بعد',
        },
      );

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    final base = AppSettings.defaults().raw;
    final merged = <String, dynamic>{...base, ...map};
    final lang = (merged['languageCode'] ?? 'ar').toString() == 'en' ? 'en' : 'ar';
    final themeStr = (merged['themeMode'] ?? 'dark').toString();
    final themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final parsedTax = double.tryParse((merged['taxRate'] ?? '0').toString()) ?? 0;
    final clampedTax = parsedTax.clamp(0, 100).toDouble();

    return AppSettings(
      languageCode: lang,
      themeMode: themeMode,
      storeNameAr: (merged['storeNameAr'] ?? base['storeNameAr']).toString(),
      storeNameEn: (merged['storeNameEn'] ?? base['storeNameEn']).toString(),
      currencyName: (merged['currencyName'] ?? base['currencyName']).toString(),
      currencySymbol: (merged['currencySymbol'] ?? base['currencySymbol']).toString(),
      appLabel: (merged['appLabel'] ?? base['appLabel']).toString(),
      taxRate: clampedTax,
      invoicePrefix: (merged['invoicePrefix'] ?? 'INV-').toString(),
      purchasePrefix: (merged['purchasePrefix'] ?? 'PUR-').toString(),
      receiptPrefix: (merged['receiptPrefix'] ?? 'RCP-').toString(),
      nextSalesNumber: (merged['nextSalesNumber'] ?? '10000').toString(),
      nextPurchaseNumber: (merged['nextPurchaseNumber'] ?? '5000').toString(),
      printAction: (merged['printAction'] ?? 'pdf').toString(),
      autoPrintSales: merged['autoPrintSales'] == true,
      autoPrintPurchases: merged['autoPrintPurchases'] == true,
      blockSaleOnZeroStock: merged['blockSaleOnZeroStock'] == true,
      lowStockAlert: merged['lowStockAlert'] == true,
      showPartyBalanceInInvoices: merged['showPartyBalanceInInvoices'] == true,
      biometricLogin: merged['biometricLogin'] == true,
      lockMethod: (merged['lockMethod'] ?? 'رمز PIN').toString(),
      lastBackup: (merged['lastBackup'] ?? 'لم يتم النسخ بعد').toString(),
      lastAnnualClosing:
          (merged['lastAnnualClosing'] ?? 'لم يتم الإقفال بعد').toString(),
      raw: merged,
    );
  }

  Map<String, dynamic> toMap() => Map<String, dynamic>.from(raw);
}

class SettingsRepository {
  SettingsRepository._();
  static final SettingsRepository instance = SettingsRepository._();

  static const String _prefsKey = 'app_settings_v2';
  final ValueNotifier<AppSettings> notifier =
      ValueNotifier<AppSettings>(AppSettings.defaults());

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      final defaults = AppSettings.defaults();
      notifier.value = defaults;
      return defaults;
    }
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final settings = AppSettings.fromMap(decoded);
      notifier.value = settings;
      return settings;
    } catch (_) {
      final defaults = AppSettings.defaults();
      notifier.value = defaults;
      return defaults;
    }
  }

  Future<AppSettings> saveMap(Map<String, dynamic> nextMap) async {
    final settings = AppSettings.fromMap(nextMap);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(settings.toMap()));
    notifier.value = settings;
    return settings;
  }

  Future<AppSettings> resetToDefaults() async {
    final defaults = AppSettings.defaults();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(defaults.toMap()));
    notifier.value = defaults;
    return defaults;
  }
}
