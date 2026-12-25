import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:almuhasib_pro/main.dart';
import 'package:almuhasib_pro/repositories/settings_repository.dart';

void main() {
  testWidgets(
    'MahsabiProApp builds cleanly',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      final settings = await SettingsRepository.instance.load();

      await tester.pumpWidget(
        MahsabiProApp(
          initialSettings: settings,
        ),
      );
      await tester.pump();

      expect(find.byType(MaterialApp), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
