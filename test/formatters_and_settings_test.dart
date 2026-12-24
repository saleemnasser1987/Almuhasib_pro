import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:almuhasib_pro/repositories/settings_repository.dart';
import 'package:almuhasib_pro/utils/formatters.dart';

void main() {
  group('AppFormatters', () {
    test('formats and parses minor money values accurately', () {
      expect(AppFormatters.parseMoneyToMinor('1250.5'), equals(125050));
      expect(AppFormatters.parseMoneyToMinor('1,250.55'), equals(125055));
      expect(AppFormatters.formatMoneyMinor(125050, symbol: 'ر.ي'), equals('1,250.50 ر.ي'));
      expect(() => AppFormatters.parseMoneyToMinor('abc'), throwsFormatException);
    });

    test('formats and parses milli quantity values accurately', () {
      expect(AppFormatters.parseQtyToMilli('2.5'), equals(2500));
      expect(AppFormatters.formatQtyMilli(3000), equals('3'));
      expect(AppFormatters.formatQtyMilli(2500), equals('2.5'));
      expect(() => AppFormatters.parseQtyToMilli('bad'), throwsFormatException);
    });
  });

  group('SettingsRepository', () {
    test('persists, clamps taxRate, and resets to defaults', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepository.instance;

      final saved = await repo.saveMap({
        'languageCode': 'en',
        'themeMode': 'light',
        'taxRate': '145',
        'currencySymbol': '\$',
      });

      expect(saved.locale.languageCode, equals('en'));
      expect(saved.themeMode, equals(ThemeMode.light));
      expect(saved.taxRate, equals(100));
      expect(saved.currencySymbol, equals('\$'));

      final reloaded = await repo.load();
      expect(reloaded.taxRate, equals(100));

      final reset = await repo.resetToDefaults();
      expect(reset.languageCode, equals('ar'));
      expect(reset.themeMode, equals(ThemeMode.dark));
      expect(reset.taxRate, equals(0));
    });
  });
}
