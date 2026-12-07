import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import '../net/pairing.dart' show constEq, hex, randomBytes;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Protección de la app: huella/PIN del móvil y PIN propio de Kairo en la PC.
class Guard extends ChangeNotifier {
  Guard._();
  static final instance = Guard._();
  static const _st = FlutterSecureStorage();
  final _auth = LocalAuthentication();

  bool lockApp = false; // pedir desbloqueo al abrir Kairo
  bool confirmAuth = true; // pedir huella/PIN para aprobar acciones delicadas y funciones sensibles (móvil)
  bool hasPin = false; // PC: hay PIN configurado
  bool locked = false;
  DateTime _last = DateTime.now();
  Timer? _idle;

  Future<void> load() async {
    try {
      lockApp = await _st.read(key: 'g_lock') == '1';
      confirmAuth = await _st.read(key: 'g_confirm') != '0';
      hasPin = (await _st.read(key: 'g_pin') ?? '').isNotEmpty;
    } catch (_) {}
    locked = lockApp && (Platform.isAndroid || hasPin);
    if (Platform.isWindows) {
      _idle?.cancel();
      _idle = Timer.periodic(const Duration(minutes: 1), (_) {
        // En la PC, con PIN: se bloquea sola tras 15 min sin usar Kairo.
        if (hasPin && lockApp && !locked && DateTime.now().difference(_last).inMinutes >= 15) {
          locked = true;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  void activity() => _last = DateTime.now();

  Future<void> setLockApp(bool v) async {
    lockApp = v;
    await _st.write(key: 'g_lock', value: v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setConfirmAuth(bool v) async {
    confirmAuth = v;
    await _st.write(key: 'g_confirm', value: v ? '1' : '0');
    notifyListeners();
  }

  String _hash(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<bool> setPin(String pin) async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) return false;
    final salt = hex(randomBytes(16));
    await _st.write(key: 'g_pin', value: '$salt:${_hash(pin, salt)}');
    hasPin = true;
    notifyListeners();
    return true;
  }

  Future<void> clearPin() async {
    await _st.delete(key: 'g_pin');
    hasPin = false;
    lockApp = false;
    await _st.write(key: 'g_lock', value: '0');
    notifyListeners();
  }

  int _fails = 0;
  DateTime? _wait;

  /// Comprueba el PIN de la PC. Tras 5 fallos espera 60 s.
  Future<String?> checkPin(String pin) async {
    if (_wait != null && DateTime.now().isBefore(_wait!)) return 'Demasiados intentos. Espera ${_wait!.difference(DateTime.now()).inSeconds} s';
    final v = await _st.read(key: 'g_pin') ?? '';
    final i = v.indexOf(':');
    if (i < 0) return null;
    if (constEq(_hash(pin, v.substring(0, i)), v.substring(i + 1))) {
      _fails = 0;
      unlock();
      return null;
    }
    if (++_fails >= 5) {
      _fails = 0;
      _wait = DateTime.now().add(const Duration(seconds: 60));
    }
    return 'PIN incorrecto';
  }

  void unlock() {
    locked = false;
    activity();
    notifyListeners();
  }

  void lock() {
    if (Platform.isAndroid || hasPin) {
      locked = true;
      notifyListeners();
    }
  }

  /// Huella o PIN del teléfono (Android). Si el dispositivo no tiene bloqueo, se permite y se avisa.
  Future<bool> verify(BuildContext context, String reason, {bool force = false}) async {
    if (!Platform.isAndroid || (!confirmAuth && !force)) return true;
    try {
      if (!await _auth.isDeviceSupported()) {
        if (context.mounted) toast(context, 'Tu móvil no tiene bloqueo de pantalla: no se puede pedir huella');
        return true;
      }
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on PlatformException {
      return false;
    }
  }
}

/// Pantalla de bloqueo (PC con PIN o móvil con huella).
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final ctl = TextEditingController();
  String? err;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _bio() async {
    if (await Guard.instance.verify(context, 'Desbloquear Kairo', force: true)) Guard.instance.unlock();
  }

  Future<void> _pin() async {
    final e = await Guard.instance.checkPin(ctl.text);
    ctl.clear();
    if (mounted) setState(() => err = e);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(.7, -.8), radius: 1.3, colors: [k.accent.withValues(alpha: .14), k.bg])),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const KLogo(64, tile: true),
              const SizedBox(height: 22),
              KText('Kairo está bloqueado', style: display(context, 22)),
              const SizedBox(height: 6),
              const Signature(size: 10),
              const SizedBox(height: 18),
              if (Platform.isAndroid)
                Btn('Desbloquear', icon: KI.fingerprint, kind: BtnKind.primary, wide: true, onTap: _bio)
              else ...[
                TextField(
                  controller: ctl,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 8,
                  style: mono(context, 22, col: k.fg),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(hintText: tr('PIN'), counterText: ''),
                  onSubmitted: (_) => _pin(),
                ),
                const SizedBox(height: 10),
                Btn('Desbloquear', icon: KI.lock, kind: BtnKind.primary, wide: true, onTap: _pin),
              ],
              if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: body(context, 13, col: k.accent))),
            ]),
          ),
        ),
      ),
    );
  }
}
