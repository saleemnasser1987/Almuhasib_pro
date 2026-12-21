import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

class AppLockService {
  static const String _prefsKey = 'app_settings_v2';
  static const String _pinKey = 'app_security_pin_v1';
  static const String _defaultPin = '1234';

  static Future<Map<String, dynamic>> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const {};
    }
  }

  static Future<bool> isLocked(String lockKey) async {
    final cfg = await _loadSettings();
    final locks = cfg['locks'];
    if (locks is Map) {
      return locks[lockKey] == true;
    }
    return false;
  }

  static Future<String> getPin() async {
    final prefs = await SharedPreferences.getInstance();
    final pin = prefs.getString(_pinKey);
    if (pin != null && pin.trim().isNotEmpty) return pin.trim();
    return _defaultPin;
  }

  static Future<void> setPin(String newPin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinKey, newPin.trim());
  }

  static Future<bool> guard(BuildContext context, String lockKey) async {
    final locked = await isLocked(lockKey);
    if (!locked) return true;
    if (!context.mounted) return false;

    final expectedPin = await getPin();
    if (!context.mounted) return false;

    final ctrl = TextEditingController();
    String? errorText;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('التحقق الأمني'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('هذا القسم مقفل. أدخل رمز PIN للمتابعة.'),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(
                  hintText: 'رمز PIN',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
              onPressed: () {
                if (ctrl.text.trim() == expectedPin) {
                  Navigator.pop(ctx, true);
                } else {
                  setLocalState(() => errorText = 'رمز PIN غير صحيح');
                }
              },
              child: const Text('تأكيد', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    // Wait a frame so dialog exit animation finishes before disposing controller.
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    return ok == true;
  }
}
