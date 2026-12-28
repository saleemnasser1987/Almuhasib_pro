import 'package:flutter/services.dart';
import '../widgets/lock_gate.dart' show westernDigits;

/// يضيف فاصلة كل ثلاث خانات في الجزء الصحيح.
String groupDigits(String raw) {
  final dot = raw.indexOf('.');
  final head = dot < 0 ? raw : raw.substring(0, dot);
  final tail = dot < 0 ? '' : raw.substring(dot);
  return head.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',') + tail;
}

String amountText(num value, [int decimals = 2]) =>
    groupDigits(value.toStringAsFixed(decimals));

/// يعرض الفواصل أثناء كتابة المبلغ. يجب حذفها قبل تحويل النص إلى رقم.
class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final typed = westernDigits(newValue.text);
    final raw = typed.replaceAll(',', '').replaceAll('٫', '.');
    if (!RegExp(r'^-?\d*\.?\d*$').hasMatch(raw)) return oldValue;
    final text = groupDigits(raw);
    // إبقاء المؤشر بعد نفس عدد الخانات
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    var digits = typed.substring(0, end).replaceAll(',', '').length;
    var offset = 0;
    while (offset < text.length && digits > 0) {
      if (text[offset] != ',') digits--;
      offset++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: offset));
  }
}
