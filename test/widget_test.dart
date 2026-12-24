import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:almuhasib_pro/main.dart';
import 'package:almuhasib_pro/repositories/settings_repository.dart';

void main() {
  testWidgets(
    'MahsabiProApp builds cleanly',
    (WidgetTester tester) async {
      // ✅ لا تفتح قاعدة هنا أبداً.
      // اختبار الويدجت يختبر البناء فقط، والقاعدة لها اختباراتها الخاصة.
      // القاعدة اللي كنت تفتحها هنا كان التطبيق لا يستخدمها،
      // وكانت هي سبب التعليق 10 دقائق.
      SharedPreferences.setMockInitialValues({});

      // إعدادات من SharedPreferences فقط، بدون قاعدة
      final settings = await SettingsRepository.instance.load();

      await tester.pumpWidget(
        MahsabiProApp(
          initialSettings: settings,
        ),
      );
      await tester.pump();

      expect(find.byType(MaterialApp), findsOneWidget);
    },
    // ✅ لو علّق، يفشل بعد 30 ثانية، مو بعد 10 دقائق
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
