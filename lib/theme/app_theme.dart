import 'package:flutter/material.dart';

class AppTheme {
  static const Color bgDark = Color(0xFF1A2540);
  static const Color cardDark = Color(0xFF283A63);
  static const Color accentBlue = Color(0xFF3E8DC1);
  static const Color accentLight = Color(0xFF56B4E9);
  static const Color inputBg = Color(0xFFF3F6FA);

  static ThemeData get theme => ThemeData(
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
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(25),
            borderSide: BorderSide.none,
          ),
        ),
      );
}
