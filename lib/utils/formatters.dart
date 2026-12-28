import '../repositories/settings_repository.dart';
import 'package:intl/intl.dart';

class AppFormatters {
  static final NumberFormat _moneyFormat = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _qtyFormat = NumberFormat('#,##0.###', 'en_US');

  static String formatMoneyMinor(
    int minor, {
    String? symbol,
    bool showSymbol = true,
  }) {
    symbol ??= SettingsRepository.instance.notifier.value.currencySymbol;
    final sign = minor < 0 ? '-' : '';
    final absMinor = minor.abs();
    final major = absMinor ~/ 100;
    final rem = absMinor % 100;
    final formatted = '${NumberFormat('#,##0', 'en_US').format(major)}.${rem.toString().padLeft(2, '0')}';
    if (!showSymbol || symbol.trim().isEmpty) return '$sign$formatted';
    return '$sign$formatted ${symbol.trim()}';
  }

  static String formatQtyMilli(int milli) {
    final sign = milli < 0 ? '-' : '';
    final absMilli = milli.abs();
    final whole = absMilli ~/ 1000;
    final rem = absMilli % 1000;
    final wholeStr = NumberFormat('#,##0', 'en_US').format(whole);
    if (rem == 0) return '$sign$wholeStr';
    final frac = rem.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
    return '$sign$wholeStr.$frac';
  }

  static int parseMoneyToMinor(String input) {
    final cleaned = input.trim().replaceAll(',', '').replaceAll('٬', '');
    if (cleaned.isEmpty) {
      throw const FormatException('قيمة المبلغ فارغة');
    }
    final parts = cleaned.split('.');
    if (parts.length > 2) {
      throw FormatException('صيغة المبلغ غير صالحة: $input');
    }
    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    final whole = int.tryParse(wholePart);
    if (whole == null) {
      throw FormatException('صيغة المبلغ غير صالحة: $input');
    }
    var fracMinor = 0;
    if (parts.length == 2) {
      final fracStr = parts[1].padRight(2, '0').substring(0, 2);
      final frac = int.tryParse(fracStr);
      if (frac == null) {
        throw FormatException('الكسور العشرية غير صالحة: $input');
      }
      fracMinor = frac;
    }
    final sign = cleaned.startsWith('-') ? -1 : 1;
    return sign * (whole.abs() * 100 + fracMinor);
  }

  static int parseQtyToMilli(String input) {
    final cleaned = input.trim().replaceAll(',', '').replaceAll('٬', '');
    if (cleaned.isEmpty) {
      throw const FormatException('قيمة الكمية فارغة');
    }
    final parts = cleaned.split('.');
    if (parts.length > 2) {
      throw FormatException('صيغة الكمية غير صالحة: $input');
    }
    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    final whole = int.tryParse(wholePart);
    if (whole == null) {
      throw FormatException('صيغة الكمية غير صالحة: $input');
    }
    var fracMilli = 0;
    if (parts.length == 2) {
      final fracStr = parts[1].padRight(3, '0').substring(0, 3);
      final frac = int.tryParse(fracStr);
      if (frac == null) {
        throw FormatException('الكسور العشرية للكمية غير صالحة: $input');
      }
      fracMilli = frac;
    }
    final sign = cleaned.startsWith('-') ? -1 : 1;
    return sign * (whole.abs() * 1000 + fracMilli);
  }

  static String formatDecimal(double value) => _moneyFormat.format(value);
  static String formatQtyDouble(double value) => _qtyFormat.format(value);
}
