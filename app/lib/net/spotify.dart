import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import '../ai/secure.dart';

/// Spotify Web API con OAuth PKCE (sin secreto de cliente). Gratis: el usuario crea una app en
/// developer.spotify.com con la URI de redirección http://127.0.0.1:8899/callback y pega su Client ID.
/// Las órdenes de reproducción de la API requieren Premium: con Free se abre el contenido en la app.
class Spotify {
  Spotify._();
  static final instance = Spotify._();
  static final _st = SerialStorage();
  static const redirect = 'http://127.0.0.1:8899/callback';
  static const _scopes = 'user-read-playback-state user-modify-playback-state user-read-currently-playing';
  final status = ValueNotifier<String>('');
  String? _access;
  DateTime _exp = DateTime(2000);

  Future<String?> clientId() => _st.read(key: 'sp_client');
  Future<bool> get connected async => (await _st.read(key: 'sp_refresh') ?? '').isNotEmpty;

  Future<void> disconnect() async {
    await _st.delete(key: 'sp_refresh');
    _access = null;
    status.value = 'Desconectado';
  }

  static String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

  /// Abre el navegador para autorizar y espera la vuelta en 127.0.0.1:8899 (máx. 3 min).
  Future<String> connect(String client) async {
    client = client.trim();
    if (!RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(client)) return 'El Client ID debe tener 32 caracteres hexadecimales';
    await _st.write(key: 'sp_client', value: client);
    final rnd = Random.secure();
    final verifier = _b64(List.generate(64, (_) => rnd.nextInt(256)));
    final challenge = _b64(sha256.convert(utf8.encode(verifier)).bytes);
    final state = _b64(List.generate(16, (_) => rnd.nextInt(256)));
    final HttpServer srv;
    try {
      srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 8899);
    } catch (_) {
      return 'El puerto 8899 está ocupado; cierra lo que lo use y reintenta';
    }
    final url = Uri.https('accounts.spotify.com', '/authorize', {
      'client_id': client,
      'response_type': 'code',
      'redirect_uri': redirect,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
      'scope': _scopes,
      'state': state,
    });
    await Process.run('rundll32', ['url.dll,FileProtocolHandler', url.toString()]);
    status.value = 'Esperando autorización en el navegador…';
    try {
      final req = await srv.first.timeout(const Duration(minutes: 3));
      final q = req.uri.queryParameters;
      req.response.headers.contentType = ContentType.html;
      final ok = q['state'] == state && (q['code'] ?? '').isNotEmpty;
      req.response.write('<html><body style="font-family:sans-serif;background:#0b0908;color:#f4efe9;padding:40px">'
          '<h2>${ok ? 'Kairo conectado a Spotify ✓' : 'No se pudo conectar'}</h2><p>Ya puedes cerrar esta pestaña.</p></body></html>');
      await req.response.close();
      if (!ok) return 'Autorización cancelada o no válida';
      final t = await _token({'grant_type': 'authorization_code', 'code': q['code']!, 'redirect_uri': redirect, 'client_id': client, 'code_verifier': verifier});
      if (t == null) return 'Spotify rechazó el código';
      status.value = 'Conectado';
      return 'Conectado a Spotify';
    } on TimeoutException {
      return 'Tiempo agotado esperando la autorización';
    } finally {
      await srv.close(force: true);
    }
  }

  Future<String?> _token(Map<String, String> form) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final r = await c.postUrl(Uri.parse('https://accounts.spotify.com/api/token'));
      r.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      r.write(Uri(queryParameters: form).query);
      final res = await r.close();
      final j = jsonDecode(await utf8.decodeStream(res));
      if (res.statusCode != 200 || j is! Map || j['access_token'] == null) return null;
      _access = '${j['access_token']}';
      _exp = DateTime.now().add(Duration(seconds: ((j['expires_in'] as num?) ?? 3600).toInt() - 60));
      if (j['refresh_token'] != null) await _st.write(key: 'sp_refresh', value: '${j['refresh_token']}');
      return _access;
    } catch (_) {
      return null;
    } finally {
      c.close();
    }
  }

  Future<String?> _auth() async {
    if (_access != null && DateTime.now().isBefore(_exp)) return _access;
    final rt = await _st.read(key: 'sp_refresh'), cid = await clientId();
    if ((rt ?? '').isEmpty || (cid ?? '').isEmpty) return null;
    return _token({'grant_type': 'refresh_token', 'refresh_token': rt!, 'client_id': cid!});
  }

  /// Llamada a la API. Devuelve (código, cuerpo JSON o null).
  Future<(int, Object?)> api(String method, String path, {Map<String, String>? query, Object? body}) async {
    final tok = await _auth();
    if (tok == null) return (401, null);
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final r = await c.openUrl(method, Uri.https('api.spotify.com', '/v1$path', query));
      r.headers.set('Authorization', 'Bearer $tok');
      if (body != null) {
        r.headers.contentType = ContentType.json;
        r.write(jsonEncode(body));
      } else if (method != 'GET') {
        r.headers.contentLength = 0;
      }
      final res = await r.close().timeout(const Duration(seconds: 10));
      final txt = await utf8.decodeStream(res);
      Object? j;
      try {
        j = txt.isEmpty ? null : jsonDecode(txt);
      } catch (_) {}
      return (res.statusCode, j);
    } finally {
      c.close();
    }
  }
}
