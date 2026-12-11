import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'pairing.dart';

/// Puerto del modo puente (TV box Android en casa).
const bridgePort = 8766;

/// MAC "aa:bb:cc:dd:ee:ff" -> 6 bytes, o null si no es válida.
List<int>? parseMac(String? mac) {
  if (mac == null) return null;
  final p = mac.split(RegExp('[:-]'));
  if (p.length != 6) return null;
  final b = [for (final x in p) int.tryParse(x, radix: 16) ?? -1];
  return b.any((x) => x < 0 || x > 255) ? null : b;
}

/// Envía el paquete mágico de Wake-on-LAN a todas las redes locales (no a Tailscale).
/// Paquete mágico: 6 bytes 0xFF y la MAC repetida 16 veces (102 bytes).
List<int> magicPacket(List<int> mac) => [...List.filled(6, 255), for (var i = 0; i < 16; i++) ...mac];

Future<int> sendMagicPacket(List<int> mac) async {
  final pkt = magicPacket(mac);
  final targets = <String>{'255.255.255.255'};
  try {
    for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in ni.addresses) {
        final o = a.rawAddress;
        if (o[0] == 127 || (o[0] == 100 && o[1] >= 64 && o[1] <= 127) || (o[0] == 169 && o[1] == 254)) continue;
        targets.add('${o[0]}.${o[1]}.${o[2]}.255');
      }
    }
  } catch (_) {}
  final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    s.broadcastEnabled = true;
    for (final t in targets) {
      for (final port in const [9, 7]) {
        s.send(pkt, InternetAddress(t), port);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  } finally {
    s.close();
  }
  return targets.length;
}

bool _isTailscale(InternetAddress a) {
  final b = a.rawAddress;
  return b.length == 4 && b[0] == 100 && b[1] >= 64 && b[1] <= 127;
}

/// Firma HMAC-SHA256 de una petición de encendido.
String bridgeSign(String secretHex, String mac, int ts, String nonce) =>
    Hmac(sha256, utf8.encode(secretHex)).convert(utf8.encode('wake|${mac.toLowerCase()}|$ts|$nonce')).toString();

/// Código del puente: "krb-<ip tailscale>-<puerto>-<secreto hex de 32 B>".
String encodeBridgeCode(String ip, int port, String secretHex) => 'krb-$ip-$port-$secretHex';

({String host, int port, String secret})? decodeBridgeCode(String code) {
  final m = RegExp(r'^krb-(\d{1,3}(?:\.\d{1,3}){3})-(\d{1,5})-([0-9a-f]{64})$').firstMatch(code.trim().toLowerCase());
  if (m == null) return null;
  final ip = InternetAddress.tryParse(m.group(1)!);
  final port = int.parse(m.group(2)!);
  if (ip == null || port < 1 || port > 65535) return null;
  return (host: ip.address, port: port, secret: m.group(3)!);
}

/// Servidor del modo puente. Solo acepta peticiones desde la red Tailscale,
/// firmadas con el secreto del puente, con hora válida (±90 s) y sin repetir nonce.
class BridgeServer {
  BridgeServer._();
  static final instance = BridgeServer._();
  static const _st = FlutterSecureStorage();
  final running = ValueNotifier<bool>(false);
  final code = ValueNotifier<String>('');
  final log = ValueNotifier<List<String>>([]);
  HttpServer? _srv;
  String? _secret;
  final _nonces = <String, int>{};
  final _fails = <int>[];

  void _log(String s) {
    final t = DateTime.now();
    log.value = [...log.value.length > 40 ? log.value.sublist(log.value.length - 40) : log.value,
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} $s'];
  }

  Future<bool> wantedOnStart() async {
    try {
      return await _st.read(key: 'bridge_on') == '1';
    } catch (_) {
      return false;
    }
  }

  Future<String?> start() async {
    if (_srv != null) return null;
    InternetAddress? ts;
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (_isTailscale(a)) ts = a;
      }
    }
    if (ts == null) return 'Tailscale no está activo en este dispositivo. Ábrelo e inicia sesión primero.';
    _secret = await _st.read(key: 'bridge_secret');
    if (_secret == null || _secret!.length != 64) {
      _secret = hex(randomBytes(32));
      await _st.write(key: 'bridge_secret', value: _secret);
    }
    try {
      _srv = await HttpServer.bind(ts, bridgePort);
    } catch (e) {
      return 'No se pudo abrir el puerto $bridgePort: ${e.runtimeType}';
    }
    _srv!.listen(_onReq, onError: (Object _) {});
    await _st.write(key: 'bridge_on', value: '1');
    code.value = encodeBridgeCode(ts.address, bridgePort, _secret!);
    running.value = true;
    _log('Puente activo en ${ts.address}:$bridgePort');
    return null;
  }

  Future<void> stop() async {
    await _srv?.close(force: true);
    _srv = null;
    running.value = false;
    code.value = '';
    await _st.write(key: 'bridge_on', value: '0');
    _log('Puente detenido');
  }

  /// Cambia el secreto: los móviles vinculados al puente tendrán que leer el código nuevo.
  Future<void> rotate() async {
    await _st.delete(key: 'bridge_secret');
    if (_srv != null) {
      await stop();
      await start();
    }
  }

  Future<void> _onReq(HttpRequest r) async {
    final res = r.response;
    Future<void> end(int code, String msg) async {
      res.statusCode = code;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'ok': code == 200, 'message': msg}));
      await res.close();
    }

    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      _fails.removeWhere((t) => now - t > 60000);
      if (_fails.length >= 10) return await end(429, 'demasiados intentos');
      final from = r.connectionInfo?.remoteAddress;
      if (from == null || !_isTailscale(from)) return await end(403, 'solo Tailscale');
      if (r.method != 'POST' || r.uri.path != '/wake') return await end(404, 'no encontrado');
      if ((r.contentLength) > 1024) return await end(413, 'demasiado grande');
      final body = await utf8.decoder.bind(r).join().timeout(const Duration(seconds: 5));
      if (body.length > 1024) return await end(413, 'demasiado grande');
      final j = jsonDecode(body);
      final mac = j is Map ? j['mac'] : null, ts = j is Map ? j['ts'] : null, nonce = j is Map ? j['nonce'] : null, sig = j is Map ? j['sig'] : null;
      final macB = parseMac(mac is String ? mac : null);
      if (macB == null || ts is! int || nonce is! String || nonce.length < 16 || nonce.length > 64 || sig is! String) {
        _fails.add(now);
        return await end(400, 'petición no válida');
      }
      if ((now - ts).abs() > 90000) {
        _fails.add(now);
        return await end(401, 'hora no válida (revisa el reloj del móvil)');
      }
      _nonces.removeWhere((_, t) => now - t > 180000);
      if (_nonces.containsKey(nonce)) return await end(401, 'petición repetida');
      if (!constEq(bridgeSign(_secret!, mac as String, ts, nonce), sig)) {
        _fails.add(now);
        _log('Firma rechazada');
        return await end(401, 'firma no válida');
      }
      _nonces[nonce] = now;
      final n = await sendMagicPacket(macB);
      _log('Encendido enviado ($n redes)');
      return await end(200, 'paquete enviado');
    } catch (_) {
      try {
        await end(400, 'error');
      } catch (_) {}
    }
  }
}

/// Cliente del puente (en el móvil).
class BridgeClient {
  static const _st = FlutterSecureStorage();

  static Future<String?> savedCode() async {
    try {
      return await _st.read(key: 'k_bridge');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> save(String code) async {
    if (decodeBridgeCode(code) == null) return false;
    await _st.write(key: 'k_bridge', value: code.trim().toLowerCase());
    return true;
  }

  static Future<void> clear() => _st.delete(key: 'k_bridge');

  /// Pide al puente que encienda la PC. Devuelve null si fue bien o un mensaje de error.
  static Future<String?> wake(String mac) async {
    final c = decodeBridgeCode(await savedCode() ?? '');
    if (c == null) return 'No hay puente configurado';
    final ts = DateTime.now().millisecondsSinceEpoch;
    final nonce = hex(randomBytes(16));
    final hc = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final rq = await hc.post(c.host, c.port, '/wake');
      rq.headers.contentType = ContentType.json;
      rq.write(jsonEncode({'mac': mac.toLowerCase(), 'ts': ts, 'nonce': nonce, 'sig': bridgeSign(c.secret, mac, ts, nonce)}));
      final rs = await rq.close().timeout(const Duration(seconds: 8));
      final txt = await utf8.decoder.bind(rs).join();
      if (rs.statusCode == 200) return null;
      try {
        return 'Puente: ${(jsonDecode(txt) as Map)['message']}';
      } catch (_) {
        return 'Puente: error ${rs.statusCode}';
      }
    } catch (e) {
      return 'No se pudo contactar con el puente (${e.runtimeType})';
    } finally {
      hc.close(force: true);
    }
  }
}
