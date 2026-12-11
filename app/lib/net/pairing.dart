import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import '../app_paths.dart';

final _rnd = Random.secure();
List<int> randomBytes(int n) => List.generate(n, (_) => _rnd.nextInt(256));
String b64url(List<int> b) => base64Url.encode(b).replaceAll('=', '');
String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();

bool constEq(String a, String b) {
  if (a.length != b.length) return false;
  var r = 0;
  for (var i = 0; i < a.length; i++) {
    r |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return r == 0;
}

const _a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

String _b32(List<int> d) {
  var bits = 0, v = 0;
  final o = StringBuffer();
  for (final b in d) {
    v = (v << 8) | b;
    bits += 8;
    while (bits >= 5) {
      o.write(_a[(v >> (bits - 5)) & 31]);
      bits -= 5;
    }
    v &= (1 << bits) - 1;
  }
  if (bits > 0) o.write(_a[(v << (5 - bits)) & 31]);
  return o.toString();
}

List<int>? _unb32(String s) {
  var bits = 0, v = 0;
  final o = <int>[];
  for (final c in s.split('')) {
    final i = _a.indexOf(c);
    if (i < 0) return null;
    v = (v << 5) | i;
    bits += 5;
    if (bits >= 8) {
      o.add((v >> (bits - 8)) & 255);
      bits -= 8;
    }
    v &= (1 << bits) - 1;
  }
  return o;
}

class PairInfo {
  PairInfo(this.host, this.port, this.secret);
  final String host;
  final int port;
  final String secret;
}

/// Token de vinculación: IPv4 (4 B) + puerto (2 B) + secreto (10 B), en base32 agrupado.
String encodeToken(InternetAddress ip, int port, List<int> secret) {
  final s = _b32([...ip.rawAddress, port >> 8, port & 255, ...secret]);
  final g = [for (var i = 0; i < s.length; i += 4) s.substring(i, min(i + 4, s.length))];
  return 'kro-${g.join('-')}';
}

PairInfo? decodeToken(String t) {
  var s = t.trim().toUpperCase();
  if (!s.startsWith('KRO-')) return null;
  s = s.substring(4).replaceAll('-', '').replaceAll(' ', '');
  final b = _unb32(s);
  if (b == null || b.length < 16) return null;
  return PairInfo('${b[0]}.${b[1]}.${b[2]}.${b[3]}', (b[4] << 8) | b[5], hex(b.sublist(6, 16)));
}

class Device {
  Device(this.id, this.name, this.hash, this.created, {this.lastSeen, this.revoked = false, this.limited = false});
  final String id, name, hash;
  final int created;
  int? lastSeen;
  bool revoked;
  /// Móvil «limitado»: solo música, volumen, presentaciones, bloquear y ver el estado (sin chat ni archivos).
  bool limited;

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'hash': hash, 'created': created, 'lastSeen': lastSeen, 'revoked': revoked, if (limited) 'limited': true};

  static Device fromJson(Map<String, dynamic> j) => Device(
        j['id'] as String,
        j['name'] as String,
        j['hash'] as String,
        j['created'] as int,
        lastSeen: j['lastSeen'] as int?,
        revoked: j['revoked'] == true,
        limited: j['limited'] == true,
      );
}

/// Dispositivos vinculados. Solo se guarda el hash SHA-256 del token.
/// Archivo: %APPDATA%\Kairo\devices.json
class DeviceStore {
  final devices = ValueNotifier<List<Device>>([]);
  late File _f;

  Future<void> load() async {
    final dir = appDataBase;
    _f = File('$dir${Platform.pathSeparator}Kairo${Platform.pathSeparator}devices.json');
    if (await _f.exists()) {
      try {
        final l = jsonDecode(await _f.readAsString()) as List;
        devices.value = [for (final j in l) Device.fromJson(j as Map<String, dynamic>)];
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    await _f.parent.create(recursive: true);
    await _f.writeAsString(jsonEncode([for (final d in devices.value) d.toJson()]));
  }

  Future<(Device, String)> add(String name) async {
    final token = b64url(randomBytes(32));
    final d = Device(b64url(randomBytes(9)), name, sha256Hex(token), DateTime.now().millisecondsSinceEpoch);
    devices.value = [...devices.value, d];
    await _save();
    return (d, token);
  }

  Device? auth(String id, String token) {
    for (final d in devices.value) {
      if (d.id == id) return (!d.revoked && constEq(d.hash, sha256Hex(token))) ? d : null;
    }
    return null;
  }

  Future<void> touch(Device d) async {
    d.lastSeen = DateTime.now().millisecondsSinceEpoch;
    await _save();
  }

  Future<void> setLimited(String id, bool v) async {
    for (final d in devices.value) {
      if (d.id == id) d.limited = v;
    }
    devices.value = [...devices.value];
    await _save();
  }

  Future<void> revoke(String id) async {
    for (final d in devices.value) {
      if (d.id == id) d.revoked = true;
    }
    devices.value = [...devices.value];
    await _save();
  }
}
