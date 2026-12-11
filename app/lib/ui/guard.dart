import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import '../net/pairing.dart' show constEq, hex, randomBytes;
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

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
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
  bool _failsLoaded = false;

  /// Comprueba el PIN de la PC. Cada 5 fallos hay que esperar, y cada vez más (1, 5, 15 y 60 min). La cuenta se guarda:
  /// cerrar y abrir Kairo no la pone a cero.
  Future<String?> checkPin(String pin) async {
    if (!_failsLoaded) {
      _failsLoaded = true;
      final p = (await _st.read(key: 'g_fails') ?? '').split('|');
      if (p.length == 2) {
        _fails = int.tryParse(p[0]) ?? 0;
        final t = int.tryParse(p[1]) ?? 0;
        // Nunca más de una hora, aunque cambie el reloj.
        if (t > 0) _wait = DateTime.fromMillisecondsSinceEpoch(t.clamp(0, DateTime.now().millisecondsSinceEpoch + 3600000));
      }
    }
    if (_wait != null && DateTime.now().isBefore(_wait!)) {
      final s = _wait!.difference(DateTime.now()).inSeconds + 1;
      return 'Demasiados intentos. Espera ${s < 90 ? '$s s' : '${(s / 60).ceil()} min'}';
    }
    final v = await _st.read(key: 'g_pin') ?? '';
    final i = v.indexOf(':');
    if (i < 0) return null;
    if (constEq(_hash(pin, v.substring(0, i)), v.substring(i + 1))) {
      _fails = 0;
      _wait = null;
      await _st.delete(key: 'g_fails');
      unlock();
      return null;
    }
    if (++_fails % 5 == 0) _wait = DateTime.now().add(Duration(minutes: const [1, 5, 15, 60][(_fails ~/ 5 - 1).clamp(0, 3)]));
    await _st.write(key: 'g_fails', value: '$_fails|${_wait?.millisecondsSinceEpoch ?? 0}');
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

