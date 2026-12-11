// Prueba de seguridad contra el anfitrión de Kairo que esté corriendo en esta PC.
// Uso: dart run tool/security_probe.dart   (no usa credenciales reales; no ejecuta nada en la PC)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const port = 8765;
var pass = 0, fail = 0;

String env(String type, Map<String, Object?> p) =>
    jsonEncode({'v': 1, 'id': 'probe${DateTime.now().microsecondsSinceEpoch}', 'type': type, 'ts': 0, 'p': p});

Future<WebSocket?> open() async {
  try {
    return await WebSocket.connect('ws://127.0.0.1:$port/ws').timeout(const Duration(seconds: 3));
  } catch (_) {
    return null;
  }
}

var fails = 0;

/// Cada intento fallido cuenta para el bloqueo anti-fuerza bruta (8/min): se espera antes de llegar.
Future<(String?, int?)> probe(String raw, {bool countsAsFail = true}) async {
  if (countsAsFail && ++fails % 7 == 0) {
    stdout.writeln('… esperando 62 s (el anfitrión limita 8 fallos por minuto)');
    await Future<void>.delayed(const Duration(seconds: 62));
  }
  final ws = await open();
  if (ws == null) return (null, -2);
  final c = Completer<(String?, int?)>();
  ws.listen((m) {
    if (!c.isCompleted) c.complete(('$m', null));
  }, onDone: () {
    if (!c.isCompleted) c.complete((null, ws.closeCode));
  });
  ws.add(raw);
  final r = await c.future.timeout(const Duration(seconds: 12), onTimeout: () => (null, -1));
  await ws.close();
  return r;
}

void check(String name, bool ok, [String detail = '']) {
  ok ? pass++ : fail++;
  stdout.writeln('${ok ? 'OK   ' : 'FALLO'} $name${detail.isEmpty ? '' : '  ($detail)'}');
}

Future<void> main() async {
  if (await open() == null) {
    stdout.writeln('Kairo no está abierto en esta PC: no hay nada que probar.');
    exit(2);
  }
  for (final t in ['chat_list', 'chat_send', 'settings_set', 'input', 'screen_view', 'file_get', 'file_put', 'clip_get', 'action_run', 'mem_list', 'ai_export', 'panic']) {
    final (m, _) = await probe(env(t, {'chatId': 'x', 'path': 'C:/Windows/win.ini', 'kind': 'move', 'key': 'remoteInput', 'value': true}));
    check('Sin autenticar: «$t» rechazado', (m ?? '').contains('unauthorized'), m ?? 'sin respuesta');
  }
  final (h, _) = await probe(env('hello', {'deviceId': 'AAAAAAAAAAAA', 'token': 'falso'}));
  check('Token falso rechazado', (h ?? '').contains('"auth"'), h ?? '');
  final (pr, _) = await probe(env('pair', {'secret': '00112233445566778899', 'name': 'atacante'}));
  check('Código de vinculación falso rechazado', (pr ?? '').contains('pair_invalid'), pr ?? '');
  final (_, big) = await probe('x' * 70000, countsAsFail: false);
  check('Mensaje > 64 KB corta la conexión', big == WebSocketStatus.messageTooBig, 'código $big');
  for (final raw in ['{', '{"v":1}', jsonEncode({'v': 1, 'id': 1, 'type': []}), '\u0000']) {
    final (m, _) = await probe(raw);
    check('Mensaje malformado se rechaza sin romper nada', (m ?? '').contains('bad_message'), m ?? '');
  }
  final c = HttpClient();
  for (final p in ['/', '/ws/../admin', '/api', '/%2e%2e/windows/win.ini']) {
    try {
      final r = await (await c.get('127.0.0.1', port, p)).close();
      await r.drain<void>();
      check('Ruta HTTP «$p» no expone nada', r.statusCode == 404 || r.statusCode == 400, '${r.statusCode}');
    } catch (e) {
      check('Ruta HTTP «$p» no expone nada', true, 'conexión rechazada');
    }
  }
  try {
    final w = await WebSocket.connect('ws://127.0.0.1:$port/ws', headers: {'Origin': 'https://web-cualquiera.example'});
    await w.close();
    check('Una web del navegador no puede conectarse', false);
  } catch (_) {
    check('Una web del navegador no puede conectarse', true);
  }
  c.close();
  check('El servidor sigue vivo tras todo lo anterior', await open() != null);
  // Fuerza bruta: tras muchos fallos seguidos el anfitrión bloquea conexiones nuevas un minuto.
  await Future<void>.delayed(const Duration(seconds: 62));
  var blocked = false;
  for (var i = 0; i < 12 && !blocked; i++) {
    final (m, code) = await probe(env('hello', {'deviceId': 'BBBBBBBBBBBB', 'token': 'x$i'}), countsAsFail: false);
    if (m == null && (code == -2 || code == -1)) blocked = true;
  }
  final r2 = await () async {
    try {
      final rq = await HttpClient().get('127.0.0.1', port, '/ws');
      rq.headers
        ..set('Connection', 'Upgrade')
        ..set('Upgrade', 'websocket')
        ..set('Sec-WebSocket-Version', '13')
        ..set('Sec-WebSocket-Key', base64Encode(List.filled(16, 7)));
      final r = await rq.close();
      return r.statusCode;
    } catch (_) {
      return -1;
    }
  }();
  check('Fuerza bruta: el anfitrión bloquea temporalmente (429)', blocked || r2 == 429, 'estado $r2');
  stdout.writeln('\n$pass correctas, $fail fallidas. (Espera 1 minuto antes de reconectar: el bloqueo anti-fuerza bruta sigue activo.)');
  exit(fail == 0 ? 0 : 1);
}
