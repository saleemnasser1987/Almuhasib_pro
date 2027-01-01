import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/app_lock_service.dart';

const appLockKey = 'app_lock_enabled';
const cashierPinKey = 'cashier_pin';

/// صحيح عند الدخول برمز الكاشير.
final isCashier = ValueNotifier<bool>(false);
final lockNow = ValueNotifier<int>(0);
final appNavigator = GlobalKey<NavigatorState>();

String westernDigits(String s) => s.replaceAllMapped(
    RegExp('[٠-٩۰-۹]'), (m) => '${m[0]!.codeUnitAt(0) & 0xF}');

/// يحجب التطبيق برمز PIN عند الفتح وبعد دقيقة في الخلفية.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool? locked; // null أثناء قراءة الإعداد
  String entered = '', pin = '', cashierPin = '';
  bool wrong = false;
  DateTime? leftAt;
  final auth = LocalAuthentication();
  bool fingerprint = false, asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lockNow.addListener(_lockIfEnabled);
    _lockIfEnabled();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lockNow.removeListener(_lockIfEnabled);
    super.dispose();
  }

  Future<void> _lockIfEnabled() async {
    final enabled =
        (await SharedPreferences.getInstance()).getBool(appLockKey) ?? false;
    final saved = enabled ? westernDigits(await AppLockService.getPin()) : '';
    final cashier =
        (await SharedPreferences.getInstance()).getString(cashierPinKey) ?? '';
    if (mounted) {
      setState(() {
        cashierPin = cashier;
        fingerprint = false;
        pin = saved;
        entered = '';
        locked = enabled;
      });
    }
    if (!enabled || cashier.isNotEmpty) return;
    try {
      final ready = (await auth.getAvailableBiometrics()).isNotEmpty;
      if (!mounted) return;
      setState(() => fingerprint = ready);
      if (ready) await _useFingerprint();
    } catch (_) {
      // يبقى رمز PIN متاحاً دائماً
    }
  }

  Future<void> _useFingerprint() async {
    if (asking) return;
    asking = true;
    try {
      final ok = await auth.authenticate(
        localizedReason: 'افتح التطبيق بالبصمة',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (ok && mounted) {
        isCashier.value = false;
        setState(() => locked = false);
      }
    } catch (_) {
    } finally {
      asking = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) leftAt = DateTime.now();
    if (state == AppLifecycleState.resumed &&
        leftAt != null &&
        DateTime.now().difference(leftAt!).inSeconds >= 60) {
      _lockIfEnabled();
    }
  }

  void _press(String key) {
    setState(() {
      wrong = false;
      if (key == '⌫') {
        if (entered.isNotEmpty) entered = entered.substring(0, entered.length - 1);
        return;
      }
      entered += key;
      final asCashier = cashierPin.isNotEmpty && entered == cashierPin;
      if (entered == pin || asCashier) {
        // لا تبقى شاشات المدير مفتوحة أمام الكاشير
        if (asCashier) appNavigator.currentState?.popUntil((r) => r.isFirst);
        isCashier.value = asCashier;
        locked = false;
      } else {
        final longest = pin.length > cashierPin.length ? pin.length : cashierPin.length;
        if (entered.length < longest) return;
        wrong = true;
      }
      entered = '';
    });
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (locked != false)
          Positioned.fill(
            child: Material(
              color: const Color(0xFF0F2A2E),
              child: locked == null
                  ? const SizedBox()
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.lock, size: 48, color: Color(0xFFF2B544)),
                      const SizedBox(height: 12),
                      Text(wrong ? 'رمز غير صحيح' : 'أدخل رمز PIN',
                          style: const TextStyle(color: Colors.white, fontSize: 18)),
                      Text('●' * entered.length,
                          style: const TextStyle(color: Colors.white, fontSize: 24)),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: 270,
                        child: Wrap(
                          textDirection: TextDirection.ltr,
                          children: [
                            for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '⌫'])
                              SizedBox(
                                width: 90,
                                height: 68,
                                child: k.isEmpty
                                    ? (fingerprint
                                        ? IconButton(
                                            iconSize: 34,
                                            color: const Color(0xFFF2B544),
                                            icon: const Icon(Icons.fingerprint),
                                            onPressed: _useFingerprint,
                                          )
                                        : null)
                                    : TextButton(
                                        onPressed: () => _press(k),
                                        child: Text(k,
                                            style: const TextStyle(color: Colors.white, fontSize: 26)),
                                      ),
                              ),
                          ],
                        ),
                      ),
                    ]),
            ),
          ),
      ]);
}
