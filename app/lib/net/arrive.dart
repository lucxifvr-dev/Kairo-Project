import 'dart:async';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'client.dart';

/// «Encender la PC al llegar a casa» (móvil).
/// Casa = la red WiFi que el usuario marcó (se reconoce por su subred, p. ej. 192.168.1.x: así no hace falta el permiso
/// de ubicación que Android exige para leer el nombre del WiFi). Cuando el móvil vuelve a esa red después de haber
/// estado fuera, envía el paquete de encendido. Como mucho una vez cada 6 h. Funciona mientras Kairo sigue vivo en
/// segundo plano (la notificación fija lo mantiene).
class ArriveHome {
  ArriveHome._();
  static final instance = ArriveHome._();
  static const _st = FlutterSecureStorage();
  Timer? _t;
  bool? _wasHome;

  /// Subred del WiFi actual («192.168.1») o null si no hay WiFi.
  static Future<String?> wifiSubnet() async {
    try {
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        final n = i.name.toLowerCase();
        if (!(n.startsWith('wlan') || n.startsWith('wifi') || n.startsWith('en'))) continue;
        for (final a in i.addresses) {
          final b = a.rawAddress;
          final private = b[0] == 10 || (b[0] == 192 && b[1] == 168) || (b[0] == 172 && b[1] >= 16 && b[1] <= 31);
          if (private) return '${b[0]}.${b[1]}.${b[2]}';
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> get enabled async => await _st.read(key: 'k_home_on') == '1';
  Future<String?> get home async => _st.read(key: 'k_home_net');

  Future<void> setHome(String net) => _st.write(key: 'k_home_net', value: net);
  Future<void> setEnabled(bool v) => _st.write(key: 'k_home_on', value: v ? '1' : '0');

  void start(ClientConn c) {
    _t?.cancel();
    _t = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(_tick(c)));
    unawaited(_tick(c));
  }

  Future<void> _tick(ClientConn c) async {
    if (!await enabled) return;
    final h = await home;
    if (h == null) return;
    final now = await wifiSubnet();
    final atHome = now == h;
    final was = _wasHome;
    _wasHome = atHome;
    // Solo al LLEGAR (antes fuera, ahora en casa) y si la PC no está ya conectada.
    if (was == false && atHome && c.state.value != 'conectado') {
      final last = int.tryParse(await _st.read(key: 'k_home_last') ?? '') ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last < 6 * 3600 * 1000) return;
      await _st.write(key: 'k_home_last', value: '${DateTime.now().millisecondsSinceEpoch}');
      await c.wake();
    }
  }
}
