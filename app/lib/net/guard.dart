import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'pairing.dart' show hex, randomBytes;

/// Guardián de Kairo: servicio de Windows siempre activo (guard/KairoGuard.cs) que, con una orden
/// firmada, abre Kairo o apaga/reinicia/suspende la PC aunque Kairo esté cerrado.
const guardPort = 8767;

/// En la PC: clave del guardián y direcciones donde escucha. Se envía solo a móviles ya autenticados.
Future<Map<String, Object?>> guardInfo() async {
  if (!Platform.isWindows) return const {};
  try {
    final base = Platform.environment['ProgramData'] ?? r'C:\ProgramData';
    final key = (await File('$base${Platform.pathSeparator}Kairo${Platform.pathSeparator}guard.key').readAsString()).trim();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) return const {};
    final ips = <String>[];
    for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in ni.addresses) {
        final b = a.rawAddress;
        final private = b[0] == 10 || (b[0] == 192 && b[1] == 168) || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
        if (private) ips.add(a.address);
      }
    }
    return {'key': key, 'ips': ips};
  } catch (_) {
    return const {}; // el guardián no está instalado
  }
}

/// En el móvil: guarda la clave y envía órdenes al guardián por UDP (Wi-Fi de casa o Tailscale).
class GuardClient {
  static const _st = FlutterSecureStorage();

  static Future<void> save(Map<String, dynamic> info) async {
    final key = '${info['key'] ?? ''}';
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) return;
    await _st.write(key: 'k_guard', value: key);
    await _st.write(key: 'k_guard_ips', value: jsonEncode([for (final i in (info['ips'] as List? ?? const [])) '$i']));
  }

  static Future<bool> get available async => (await _st.read(key: 'k_guard') ?? '').length == 64;

  /// Envía [cmd] (start, shutdown, restart, sleep, cancel, ping). Devuelve (ok, mensaje).
  static Future<(bool, String)> send(String cmd) async {
    final key = await _st.read(key: 'k_guard') ?? '';
    if (key.length != 64) return (false, 'Conéctate una vez con la PC encendida para activar el guardián');
    final ips = [for (final i in jsonDecode(await _st.read(key: 'k_guard_ips') ?? '[]') as List) '$i'];
    final ts = DateTime.now().millisecondsSinceEpoch;
    final base = 'KG1|$cmd|$ts|${hex(randomBytes(12))}';
    final sig = Hmac(sha256, ascii.encode(key)).convert(ascii.encode(base)).toString();
    final msg = ascii.encode('$base|$sig');
    // Destinos: las IP conocidas de la PC (casa y Tailscale) y el difusor de cada red local del móvil.
    final targets = <String>{...ips, '255.255.255.255'};
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in ni.addresses) {
          final o = a.rawAddress;
          if (o[0] == 127 || (o[0] == 100 && o[1] >= 64 && o[1] <= 127)) continue;
          targets.add('${o[0]}.${o[1]}.${o[2]}.255');
        }
      }
    } catch (_) {}
    final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final done = Completer<(bool, String)>();
    sock.broadcastEnabled = true;
    sock.listen((e) {
      if (e != RawSocketEvent.read || done.isCompleted) return;
      final d = sock.receive();
      if (d == null) return;
      final r = utf8.decode(d.data, allowMalformed: true);
      final i = r.indexOf('|');
      if (i > 0) done.complete((r.startsWith('OK'), r.substring(i + 1)));
    });
    for (final t in targets) {
      try {
        sock.send(msg, InternetAddress(t), guardPort);
      } catch (_) {}
    }
    final r = await done.future.timeout(const Duration(seconds: 4),
        onTimeout: () => (false, 'La PC no respondió: ¿está apagada (usa Encender), sin red o fuera de tu Wi-Fi sin Tailscale?'));
    sock.close();
    return r;
  }
}
