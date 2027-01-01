import 'widgets/lock_gate.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/database/app_database.dart';
import 'repositories/settings_repository.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };

  ErrorWidget.builder = (details) {
    return Material(
      color: AppTheme.bgDark,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.amber, size: 48),
              const SizedBox(height: 12),
              const Text(
                'حدث خطأ غير متوقع أثناء عرض الشاشة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                details.exceptionAsString(),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                textAlign: TextAlign.center,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  };

  await runZonedGuarded(() async {
    final initialSettings = await SettingsRepository.instance.load();
    await AppDatabase.instance.database;

    runApp(MahsabiProApp(initialSettings: initialSettings));
  }, (error, stackTrace) {
    debugPrint('Uncaught zone error: $error');
  });
}

class MahsabiProApp extends StatelessWidget {
  final AppSettings initialSettings;

  const MahsabiProApp({
    super.key,
    required this.initialSettings,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: SettingsRepository.instance.notifier,
      builder: (context, settings, _) {
        return MaterialApp(
          title: AppTheme.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          locale: settings.locale,
          supportedLocales: const [
            Locale('ar', 'YE'),
            Locale('en', 'US'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          navigatorKey: appNavigator,
          builder: (context, child) => LockGate(child: child!),
          home: const HomeScreen(),
        );
      },
    );
  }
}
