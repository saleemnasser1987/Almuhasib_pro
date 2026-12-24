import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:almuhasib_pro/core/database/app_database.dart';
import 'package:almuhasib_pro/main.dart';
import 'package:almuhasib_pro/repositories/settings_repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('MahsabiProApp builds cleanly', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final appDb = await AppDatabase.openInMemoryForTesting();
    final settings = await SettingsRepository.instance.load();

    await tester.pumpWidget(
      MahsabiProApp(
        initialSettings: settings,
        appDatabase: appDb,
      ),
    );
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);

    await appDb.close();
  });
}
