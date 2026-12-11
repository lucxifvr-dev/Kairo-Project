import 'dart:convert';
import 'dart:math';

final _r = Random.secure();
const _al = 'abcdefghijklmnopqrstuvwxyz0123456789';

/// Id de llamada de 9 caracteres alfanuméricos (algunos proveedores lo exigen).
String newCallId() => List.generate(9, (_) => _al[_r.nextInt(_al.length)]).join();

class AiError implements Exception {
  AiError(this.status, this.message, [this.retryAfter]);
  final int status;
  final String message;
  final Duration? retryAfter;

  String get friendly => switch (status) {
        0 => message,
        400 => 'Petición o clave no válida: $message',
        401 || 403 => 'Clave sin permiso o no válida: $message',
        404 => 'Modelo no encontrado: $message',
        413 => 'El mensaje no cabe en el límite de esta IA: $message',
        402 || 429 => 'Cuota o límite alcanzado (espera o cambia de modelo): $message',
        503 || 529 => 'Sus servidores están saturados ahora mismo. No es tu clave: suele pasar en unos minutos y mientras responde otra IA.',
        >= 500 => 'El servicio de la IA falló ($status): $message',
        _ => 'Error $status: $message',
      };

  @override
  String toString() => friendly;

  static AiError fromBody(int status, String body, [Duration? ra]) {
    var m = body;
    try {
      final j = jsonDecode(body);
      m = (j['error'] is Map ? j['error']['message'] : j['error'] ?? j['message'] ?? body).toString();
    } catch (_) {}
    return AiError(status, m.length > 300 ? m.substring(0, 300) : m, ra ?? retryIn(body));
  }

  /// Espera que pide el proveedor dentro del texto del error («try again in 26.6s», "retryDelay": "31s", «Retry after 37s»).
  static Duration? retryIn(String body) {
    final ms = RegExp(r'try again in (?:(\d+)m)?([\d.]+)(ms|s)', caseSensitive: false).firstMatch(body);
    if (ms != null) {
      final v = double.tryParse(ms[2]!) ?? 1;
      final sec = ms[3] == 'ms' ? 1 : v.ceil();
      return Duration(minutes: int.tryParse(ms[1] ?? '') ?? 0, seconds: sec + 1);
    }
    final s = RegExp(r'(?:retryDelay"\s*:\s*"|retry (?:after|in) )([\d.]+)\s*s', caseSensitive: false).firstMatch(body);
    final v = double.tryParse(s?[1] ?? '');
    return v == null ? null : Duration(seconds: v.ceil() + 1);
  }
}

/// ¿La IA se ha descontrolado? Detecta una respuesta que acaba en una ristra de puntos («Listo! El … … … …») o en el
/// mismo trocito repetido sin parar. Mira solo el final, así se corta a los pocos segundos.
bool garbled(String text) {
  final tail = text.length > 400 ? text.substring(text.length - 400) : text;
  final t = tail.replaceAll(RegExp(r'\s+'), '');
  if (t.length < 30) return false;
  final end = t.substring(t.length > 60 ? t.length - 60 : 0);
  final dots = RegExp('[.…]').allMatches(end).length;
  if (dots >= 24 && dots / end.length > .6) return true;
  final rep = RegExp(r'(\S{2,12}?)\1{14,}$').firstMatch(t);
  return rep != null && RegExp(r'\p{L}', unicode: true).hasMatch(rep[1]!);
}

class NCall {
  NCall(this.id, this.name, this.args);
  final String id, name;
  final Map<String, dynamic> args;
}

/// Mensaje neutral (independiente del proveedor).
class NMsg {
  NMsg(this.role, this.text, {this.calls = const [], this.callId, this.name, this.raw, this.rawFrom, this.image});
  factory NMsg.user(String t) => NMsg('user', t);
  factory NMsg.assistant(String t, {List<NCall> calls = const [], Object? raw, String? rawFrom}) =>
      NMsg('assistant', t, calls: calls, raw: raw, rawFrom: rawFrom);
  factory NMsg.tool(String callId, String name, String t, {String? image}) => NMsg('tool', t, callId: callId, name: name, image: image);

  final String role, text;
  final List<NCall> calls;
  final String? callId, name, rawFrom;
  final String? image; // JPEG en base64 adjunto al resultado de una herramienta (solo lo usa Gemini)
  final Object? raw; // partes crudas del proveedor que generó el turno (solo se reusan con él)
}

sealed class AiEvent {}

class AiUsed extends AiEvent {
  AiUsed(this.id, this.name);
  final String id, name;
}

class AiText extends AiEvent {
  AiText(this.text);
  final String text;
}

class AiToolCall extends AiEvent {
  AiToolCall(this.call);
  final NCall call;
}

class AiRaw extends AiEvent {
  AiRaw(this.parts, this.from);
  final Object parts;
  final String from;
}

class AiReset extends AiEvent {}

class AiUsage extends AiEvent {
  AiUsage(this.text);
  final String text;
}

abstract class LlmProvider {
  String get id;
  Stream<AiEvent> round(List<NMsg> convo, {String? system, List<Map<String, dynamic>>? tools});
}
