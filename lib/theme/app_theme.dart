import 'package:flutter/material.dart';

class AppTheme {
  static const String appName = 'AlmuhasibPro';

  static const Color bgDark = Color(0xFF1A2540);
  static const Color cardDark = Color(0xFF283A63);
  static const Color accentBlue = Color(0xFF3E8DC1);
  static const Color accentLight = Color(0xFF56B4E9);
  static const Color inputBg = Color(0xFFF3F6FA);

  static const Color bgLight = Color(0xFFF4F6FA);
  static const Color cardLight = Color(0xFFFFFFFF);

  static ThemeData get theme => darkTheme;

  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bgDark,
        fontFamily: 'Cairo',
        colorScheme: const ColorScheme.dark(
          primary: accentBlue,
          secondary: accentLight,
          surface: cardDark,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bgDark,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        cardTheme: CardThemeData(
          color: cardDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: inputBg,
          hintStyle: const TextStyle(color: Colors.black45),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(25),
            borderSide: BorderSide.none,
          ),
        ),
      );

  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: bgLight,
        fontFamily: 'Cairo',
        colorScheme: const ColorScheme.light(
          primary: accentBlue,
          secondary: accentLight,
          surface: cardLight,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bgLight,
          foregroundColor: Color(0xFF111827),
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF111827),
          ),
        ),
        cardTheme: CardThemeData(
          color: cardLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: inputBg,
          hintStyle: const TextStyle(color: Colors.black45),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(25),
            borderSide: BorderSide.none,
          ),
        ),
      );
}
