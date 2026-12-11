import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'bridge.dart';
import 'guard.dart';
import 'pairing.dart';
import 'protocol.dart';

class _Reject implements Exception {
  _Reject(this.code);
  final String code;
}

/// Cliente WebSocket (Android): vinculación, credenciales cifradas en el
/// almacén seguro del sistema y reconexión automática con backoff.
class ClientConn {
  static const _st = FlutterSecureStorage();
  final state = ValueNotifier<String>('desconectado');
  final logs = ValueNotifier<List<String>>([]);
  final rtt = ValueNotifier<int?>(null);
  final paired = ValueNotifier<bool>(false);
  final queue = ValueNotifier<List<String>>([]); // tareas para ejecutar cuando la PC encienda
  final wakeStatus = ValueNotifier<String>('');
  final _noticeC = StreamController<String>.broadcast();
  Stream<String> get notices => _noticeC.stream; // avisos del PC (presupuesto, tareas programadas)
  final _ringC = StreamController<void>.broadcast();
  final _chatsC = StreamController<void>.broadcast();
  Stream<void> get chatChanges => _chatsC.stream; // otro dispositivo creó, borró o cambió un chat
  Stream<void> get rings => _ringC.stream; // «busca mi móvil» desde la PC
  final macInfo = ValueNotifier<String>(''); // MAC de la PC guardada ('' = no la tiene)
  String? _mac;
  Timer? _wakeTimer;
  WebSocket? _ws;
  String _host = '';
  String? _id, _token;
  int _port = defaultPort, _retry = 0;
  bool _want = false;
  Timer? _timer;
  final _pending = <String, Completer<Envelope>>{};
  final _streams = <String, StreamController<Envelope>>{};

  void _log(String s) {
    final t = DateTime.now().toIso8601String().substring(11, 19);
    final l = [...logs.value, '$t $s'];
    logs.value = l.length > 200 ? l.sublist(l.length - 200) : l;
  }

  String _short(Object e) {
    final t = '$e'.replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 140 ? t.substring(0, 140) : t;
  }

  Future<void> loadSaved() async {
    try {
      _host = await _st.read(key: 'k_host') ?? '';
      _port = int.tryParse(await _st.read(key: 'k_port') ?? '') ?? defaultPort;
      _id = await _st.read(key: 'k_id');
      _token = await _st.read(key: 'k_tok');
      _mac = await _st.read(key: 'k_mac');
      macInfo.value = _mac ?? '';
      try {
        final q = jsonDecode(await _st.read(key: 'k_queue') ?? '[]') as List;
        queue.value = [for (final t in q) '$t'];
      } catch (_) {}
      paired.value = _host.isNotEmpty && _id != null && _token != null;
    } catch (e) {
      _log('Almacén seguro ilegible (${_short(e)}); se limpia');
      try {
        await _st.deleteAll();
      } catch (_) {}
      _id = _token = null;
      paired.value = false;
    }
  }

  /// Guarda las credenciales; si el almacén falla, lo limpia y reintenta.
  /// Si aun así falla, el vínculo vive solo en memoria hasta cerrar la app.
  Future<void> _saveCreds() async {
    Future<void> w() async {
      await _st.write(key: 'k_host', value: _host);
      await _st.write(key: 'k_port', value: '$_port');
      await _st.write(key: 'k_id', value: _id);
      await _st.write(key: 'k_tok', value: _token);
    }

    try {
      await w();
    } catch (e) {
      _log('Almacén seguro falló (${_short(e)}); reintentando limpio');
      try {
        await _st.deleteAll();
        await w();
      } catch (e2) {
        _log('No se pudo guardar el vínculo (${_short(e2)}). Durará hasta cerrar la app.');
      }
    }
  }

  Future<void> pair(String tokenStr, {String name = 'Android'}) async {
    final info = decodeToken(tokenStr);
    if (info == null) {
      _log('Token no válido');
      return;
    }
    _host = info.host;
    _port = info.port;
    _want = true;
    await _open(first: Envelope('pair', payload: {'secret': info.secret, 'name': name}), ackType: 'pair_ack', retry: false);
  }

  /// Conecta al anfitrión de esta misma PC por 127.0.0.1 (sin guardar nada en disco).
  Future<void> connectLocal(int port, String id, String token) async {
    _host = '127.0.0.1';
    _port = port;
    _id = id;
    _token = token;
    paired.value = true;
    await connect();
  }

  Future<void> connect() async {
    if (!paired.value) {
      _log('Sin vincular');
      return;
    }
    _want = true;
    _retry = 0;
    _timer?.cancel();
    await _open();
  }

  Future<void> disconnect() async {
    _want = false;
    _timer?.cancel();
    final ws = _ws;
    _ws = null;
    await ws?.close();
    state.value = 'desconectado';
    _log('Desconectado');
  }

  Future<void> forget() async {
    await disconnect();
    queue.value = [];
    _mac = null;
    macInfo.value = '';
    for (final k in ['k_host', 'k_port', 'k_id', 'k_tok', 'k_mac', 'k_queue']) {
      await _st.delete(key: k);
    }
    _id = _token = null;
    paired.value = false;
    _log('Vínculo olvidado');
  }

  Future<void> _closeSocket() async {
    final ws = _ws;
    _ws = null;
    await ws?.close();
  }

  Future<void> _open({Envelope? first, String ackType = 'hello_ack', bool retry = true}) async {
    if (!_want) return;
    state.value = 'conectando';
    try {
      final ws = await WebSocket.connect('ws://$_host:$_port/ws').timeout(const Duration(seconds: 5));
      ws.pingInterval = const Duration(seconds: 15);
      _ws = ws;
      ws.listen(_onData, onDone: _onClosed, onError: (Object _) => _onClosed());
      final ack = await _request(first ?? Envelope('hello', payload: {'deviceId': _id, 'token': _token}));
      if (ack.type == 'error') throw _Reject('${ack.payload['code']}');
      if (ack.type != ackType) throw StateError('respuesta inesperada');
      if (ackType == 'pair_ack') {
        _id = ack.payload['deviceId'] as String;
        _token = ack.payload['token'] as String;
        await _saveCreds();
        paired.value = true;
        _log('Vinculado');
      }
      final g = ack.payload['guard'];
      if (g is Map && g.isNotEmpty) unawaited(GuardClient.save(Map<String, dynamic>.from(g)));
      final mac = ack.payload['mac'];
      if (mac is String && mac.isNotEmpty && mac != _mac) {
        _mac = mac;
        macInfo.value = mac;
        try {
          await _st.write(key: 'k_mac', value: mac);
        } catch (_) {}
      }
      _wakeTimer?.cancel();
      wakeStatus.value = '';
      _retry = 0;
      state.value = 'conectado';
      _log('Conectado');
      if ((_mac ?? '').isEmpty) unawaited(refreshMac());
    } on _Reject catch (e) {
      _want = false;
      state.value = 'rechazado';
      _log('Rechazado por el PC: ${e.code}');
      await _closeSocket();
    } catch (e) {
      _log('Fallo de conexión: ${_short(e)}');
      final had = _ws != null;
      await _closeSocket();
      if (!retry) {
        _want = false;
        state.value = 'desconectado';
      } else if (!had) {
        _schedule();
      }
    }
  }

  void _onData(Object? raw) {
    final m = Envelope.decode(raw);
    if (m == null) return;
    if (m.type == 'chats_changed') {
      _chatsC.add(null);
      return;
    }
    if (m.type == 'ring') {
      _ringC.add(null);
      return;
    }
    if (m.type == 'notice') {
      _noticeC.add('${m.payload['text']}');
      return;
    }
    final sc = _streams[m.replyTo];
    if (sc != null) {
      sc.add(m);
      if (m.type == 'chat_done' || m.type == 'chat_error') {
        _streams.remove(m.replyTo);
        sc.close();
      }
      return;
    }
    _pending.remove(m.replyTo)?.complete(m);
  }

  void _onClosed() {
    _ws = null;
    for (final c in _pending.values) {
      c.completeError(StateError('conexión cerrada'));
    }
    _pending.clear();
    for (final sc in _streams.values) {
      sc.addError(StateError('conexión cerrada'));
      sc.close();
    }
    _streams.clear();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_want) {
      if (state.value != 'rechazado') state.value = 'desconectado';
      return;
    }
    state.value = 'reconectando';
    final d = Duration(seconds: min(15, 1 << min(_retry++, 4)));
    _log('Reintento en ${d.inSeconds} s');
    _timer = Timer(d, _open);
  }

  Future<Envelope> _request(Envelope m, {Duration timeout = const Duration(seconds: 5)}) {
    final c = Completer<Envelope>();
    _pending[m.id] = c;
    _ws?.add(m.encode());
    return c.future.timeout(timeout, onTimeout: () {
      _pending.remove(m.id);
      throw TimeoutException('sin respuesta');
    });
  }

  Future<Envelope> call(String type, [Map<String, Object?> payload = const {}]) async {
    if (state.value != 'conectado') throw StateError('sin conexión');
    final r = await _request(Envelope(type, payload: payload), timeout: const Duration(seconds: 10));
    if (r.type == 'error') throw StateError('${r.payload['code']}');
    return r;
  }

  Future<List<Map<String, dynamic>>> chatList() async =>
      [for (final c in (await call('chat_list')).payload['chats'] as List) Map<String, dynamic>.from(c as Map)];

  Future<String> chatNew() async => (await call('chat_new')).payload['id'] as String;

  Future<Map<String, dynamic>> chatOpen(String id) async =>
      Map<String, dynamic>.from((await call('chat_open', {'chatId': id})).payload['chat'] as Map);

  /// Igual que chatOpen, pero indica si el PC sigue generando la respuesta de ese chat.
  Future<({Map<String, dynamic> chat, bool busy})> chatOpenB(String id) async {
    final p = (await call('chat_open', {'chatId': id})).payload;
    return (chat: Map<String, dynamic>.from(p['chat'] as Map), busy: p['busy'] == true);
  }

  void chatCancel(String id) => _ws?.add(Envelope('chat_cancel', payload: {'chatId': id}).encode());

  /// Eventos chat_delta* y luego chat_done o chat_error.
  Stream<Envelope> chatSend(String chatId, String text) {
    final m = Envelope('chat_send', payload: {'chatId': chatId, 'text': text});
    final sc = StreamController<Envelope>();
    final ws = _ws;
    if (ws == null || state.value != 'conectado') {
      sc.addError(StateError('sin conexión'));
      sc.close();
    } else {
      _streams[m.id] = sc;
      ws.add(m.encode());
    }
    return sc.stream;
  }

  void confirmReply(String id, bool approve) =>
      _ws?.add(Envelope('confirm_reply', payload: {'id': id, 'approve': approve}).encode());

  Future<List<Map<String, dynamic>>> logList() async =>
      [for (final e in (await call('log_list')).payload['entries'] as List) Map<String, dynamic>.from(e as Map)];

  Future<List<Map<String, dynamic>>> chatSearch(String q) async =>
      [for (final e in (await call('chat_search', {'q': q})).payload['results'] as List) Map<String, dynamic>.from(e as Map)];

  Future<List<String>> diag() async => [for (final l in (await call('diag')).payload['lines'] as List) '$l'];

  Future<List<Map<String, dynamic>>> schedList() async =>
      [for (final e in (await call('sched_list')).payload['tasks'] as List) Map<String, dynamic>.from(e as Map)];

  Future<void> schedAdd(String text, String time, String repeat) async => call('sched_add', {'text': text, 'time': time, 'repeat': repeat});

  Future<void> schedDel(String id) async => call('sched_del', {'id': id});

  Future<void> schedToggle(String id, bool on) async => call('sched_toggle', {'id': id, 'on': on});

  Future<Map<String, dynamic>> budgetGet() async => Map<String, dynamic>.from((await call('budget_get')).payload);

  Future<void> budgetSet(int limit, bool block) async => call('budget_set', {'limit': limit, 'block': block});

  /// Petición genérica que devuelve la respuesta como mapa (tipos nuevos de 1.1).
  Future<Map<String, dynamic>> q(String type, [Map<String, Object?> payload = const {}]) async =>
      Map<String, dynamic>.from((await call(type, payload)).payload);

  /// Lista de objetos dentro de la respuesta.
  Future<List<Map<String, dynamic>>> ql(String type, String field, [Map<String, Object?> payload = const {}]) async =>
      [for (final e in ((await q(type, payload))[field] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

  Future<Map<String, dynamic>> aiExport() async => Map<String, dynamic>.from((await call('ai_export')).payload);

  Future<void> ping() async {
    if (state.value != 'conectado') {
      _log('No conectado');
      return;
    }
    final t = Stopwatch()..start();
    try {
      await _request(Envelope('ping'));
      rtt.value = t.elapsedMilliseconds;
      _log('pong ${t.elapsedMilliseconds} ms');
    } catch (e) {
      _log('ping falló: ${e.runtimeType}');
    }
  }

  /// Pide al PC su MAC (si aún no la tiene guardada o para actualizarla).
  Future<void> refreshMac() async {
    try {
      final m = (await call('mac_get')).payload['mac'];
      if (m is String && m.isNotEmpty) {
        _mac = m;
        macInfo.value = m;
        await _st.write(key: 'k_mac', value: m);
        _log('MAC de la PC recibida');
      } else {
        _log('La PC no pudo obtener su MAC');
      }
    } catch (e) {
      _log('No se pudo pedir la MAC: ${_short(e)}');
    }
  }

  Future<void> _saveQueue() async {
    try {
      await _st.write(key: 'k_queue', value: jsonEncode(queue.value));
    } catch (_) {}
  }

  Future<void> queueAdd(String t) async {
    queue.value = [...queue.value, t].take(20).toList();
    await _saveQueue();
  }

  Future<void> queueClear() async {
    queue.value = [];
    await _saveQueue();
  }

  /// Wake-on-LAN: envía el paquete mágico por la red WiFi del móvil (solo funciona en la misma red que la PC).
  Future<bool> wake() async {
    final mac = _mac;
    final b = parseMac(mac);
    if (b == null) {
      wakeStatus.value = 'No conozco la dirección MAC de la PC: conéctate una vez con la PC encendida.';
      return false;
    }
    var sent = false;
    try {
      await sendMagicPacket(b);
      sent = true;
    } catch (_) {}
    // Fuera de casa: el puente (TV box) lo reenvía dentro de la red local.
    String? viaBridge;
    if (await BridgeClient.savedCode() != null) {
      viaBridge = await BridgeClient.wake(mac!);
      if (viaBridge == null) sent = true;
    }
    if (!sent) {
      wakeStatus.value = viaBridge ?? 'No se pudo enviar el paquete de encendido';
      return false;
    }
    _log('Paquete de encendido enviado');
    wakeStatus.value = 'Paquete enviado: esperando a que la PC encienda…';
    _wakeTimer?.cancel();
    _wakeTimer = Timer(const Duration(minutes: 3), () {
      if (state.value != 'conectado') wakeStatus.value = 'La PC no respondió en 3 minutos (revisa Wake-on-LAN y que estés en el mismo WiFi).';
    });
    unawaited(connect());
    return true;
  }
}
