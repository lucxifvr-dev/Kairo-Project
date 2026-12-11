import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'types.dart';

class _Acc {
  String name = '';
  final args = StringBuffer();
}

/// Cliente para APIs compatibles con OpenAI (/chat/completions con streaming y herramientas):
/// Groq, Cerebras, Mistral, OpenRouter, Ollama local, etc.
class OpenAiCompat implements LlmProvider {
  OpenAiCompat(this.id, this.baseUrl, this.apiKey, this.model);
  @override
  final String id;
  final String baseUrl, model;
  final String? apiKey;
  bool noTools = false;
  bool _noVision = false;

  // Modelos que admiten imagen (heurística por nombre; si la API rechaza la imagen se reintenta sin ella).
  static final _visionRx = RegExp(
      r'llama-?4|scout|maverick|llava|vision|vl\b|-vl|pixtral|gemma-?[34]|gemini|gpt-4o|gpt-4\.1|gpt-5|qwen3\.[5-9]|qwen2\.5-?vl|minicpm-v|moondream|mistral-(large|medium|small)|ministral|magistral-medium|phi-?4-multimodal|kimi-k2\.[5-9]',
      caseSensitive: false);
  bool get _vision => !_noVision && _visionRx.hasMatch(model);
  bool _hasImage(List<NMsg> convo) => convo.any((m) => m.role == 'tool' && m.image != null);

  HttpClient _client() => HttpClient()..connectionTimeout = const Duration(seconds: 10);

  void _auth(HttpClientRequest r) {
    if (apiKey != null && apiKey!.isNotEmpty) r.headers.set('Authorization', 'Bearer $apiKey');
  }

  /// Los únicos gratuitos de Z.ai según sus precios oficiales. Otros «flash» (GLM-5.3-Flash, los FlashX) piden saldo,
  /// y su lista de modelos no siempre incluye los gratuitos: por eso van escritos aquí, del mejor al peor.
  static const zaiFree = ['glm-4.7-flash', 'glm-4.5-flash', 'glm-4.6v-flash'];

  Future<List<String>> listModels() async {
    final c = _client();
    try {
      final req = await c.getUrl(Uri.parse('$baseUrl/models'));
      _auth(req);
      final res = await req.close();
      final body = await utf8.decodeStream(res);
      if (res.statusCode != 200) throw AiError.fromBody(res.statusCode, body);
      if (id == 'zai') return [...zaiFree];
      final out = <String>[], withTools = <String>[];
      for (final m in (jsonDecode(body)['data'] as List? ?? const [])) {
        final mid = '${m['id']}';
        if (RegExp(r'whisper|embed|tts|guard|moderation|safeguard|image|rerank').hasMatch(mid.toLowerCase())) continue;
        if (id == 'openrouter' && !mid.endsWith(':free')) continue;
        if (id == 'nvidia' && RegExp(r'starcoder|parse|reward|retriev|nemoguard|translate|detector|gliner|clip|vila|fuyu|deplot|kosmos|paligemma').hasMatch(mid.toLowerCase())) continue;
        out.add(mid);
        final sp = m['supported_parameters'];
        if (sp is List && sp.contains('tools')) withTools.add(mid);
      }
      final r = (id == 'openrouter' && withTools.isNotEmpty) ? withTools : out;
      r.sort();
      return r;
    } finally {
      c.close();
    }
  }

  List<Map<String, dynamic>> _msgs(List<NMsg> convo, String? system) {
    final out = <Map<String, dynamic>>[];
    if (system != null) out.add({'role': 'system', 'content': system});
    var lastImg = -1, insertAt = -1;
    for (var i = 0; i < convo.length; i++) {
      if (convo[i].role == 'tool' && convo[i].image != null) lastImg = i;
    }
    var grp = false;
    for (var i = 0; i < convo.length; i++) {
      final m = convo[i];
      if (m.role != 'tool') grp = false;
      if (m.role == 'user') {
        out.add({'role': 'user', 'content': m.text});
      } else if (m.role == 'assistant') {
        out.add({
          'role': 'assistant',
          'content': m.text.isEmpty ? null : m.text,
          if (m.calls.isNotEmpty)
            'tool_calls': [
              for (final k in m.calls)
                {'id': k.id, 'type': 'function', 'function': {'name': k.name, 'arguments': jsonEncode(k.args)}}
            ],
        });
      } else {
        final seeable = m.image != null && i == lastImg && _vision;
        out.add({
          'role': 'tool',
          'tool_call_id': m.callId,
          'content': m.image == null || seeable ? m.text : '${m.text} (la imagen de la captura no es visible con este modelo: no describas la pantalla; usa screen_read)'
        });
        if (i == lastImg) grp = true;
        if (grp) insertAt = out.length;
      }
    }
    // Solo la última captura viaja, y solo a modelos con visión.
    if (insertAt >= 0 && _vision) {
      out.insert(insertAt, {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': 'Captura de pantalla (resultado de screen_capture):'},
          {'type': 'image_url', 'image_url': {'url': 'data:image/jpeg;base64,${convo[lastImg].image}'}},
        ],
      });
    }
    return out;
  }

  Future<HttpClientResponse> _post(HttpClient c, List<NMsg> convo, String? system, List<Map<String, dynamic>>? tools, bool withTools) async {
    final req = await c.postUrl(Uri.parse('$baseUrl/chat/completions'));
    _auth(req);
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode({
      'model': model,
      'stream': true,
      // Respuestas con tope: los proveedores gratuitos descuentan la reserva de salida del límite por minuto.
      if (id != 'ollama' && id != 'pollinations') 'max_tokens': 1500,
      // Más baja que la de fábrica: menos divagaciones y menos acciones equivocadas.
      if (id != 'pollinations') 'temperature': 0.5,
      // GLM piensa por defecto y se come el tope de salida antes de contestar.
      if (id == 'zai') 'thinking': {'type': 'disabled'},
      if (id == 'groq' && model.contains('gpt-oss')) 'reasoning_effort': 'low',
      'messages': _msgs(convo, system),
      if (withTools && tools != null && tools.isNotEmpty)
        'tools': [
          for (final d in tools)
            {
              'type': 'function',
              'function': {
                'name': d['name'],
                'description': d['description'],
                'parameters': d['parameters'] ?? {'type': 'object', 'properties': {}},
              }
            }
        ],
    })));
    return req.close();
  }

  @override
  Stream<AiEvent> round(List<NMsg> convo, {String? system, List<Map<String, dynamic>>? tools}) async* {
    final c = _client();
    try {
      final useTools = tools != null && tools.isNotEmpty && !noTools;
      var res = await _post(c, convo, system, tools, useTools);
      if (res.statusCode == 400 && _vision && _hasImage(convo)) {
        await res.drain<void>();
        _noVision = true; // el modelo no admite imágenes: se reintenta sin ella (sin tocar las herramientas)
        res = await _post(c, convo, system, tools, useTools);
      }
      if (res.statusCode != 200 && useTools && const {400, 404, 422}.contains(res.statusCode)) {
        await res.drain<void>();
        noTools = true; // el modelo/proveedor no admite herramientas: se reintenta solo con texto
        res = await _post(c, convo, system, tools, false);
      }
      if (res.statusCode != 200) {
        final ra = int.tryParse(res.headers.value('retry-after') ?? '');
        throw AiError.fromBody(res.statusCode, await utf8.decodeStream(res), ra == null ? null : Duration(seconds: ra));
      }
      final acc = <int, _Acc>{};
      var emitted = false;
      String? usage;
      var sawData = false;
      final raw = StringBuffer();
      await for (final line in res.transform(utf8.decoder).transform(const LineSplitter())) {
        if (!line.startsWith('data:')) {
          if (raw.length < 20000) raw.writeln(line);
          continue;
        }
        sawData = true;
        final d = line.substring(5).trim();
        if (d == '[DONE]') break;
        final j = jsonDecode(d);
        if (j is! Map) continue;
        final u = j['usage'];
        if (u is Map) usage = 'entrada ${u['prompt_tokens'] ?? '?'} · salida ${u['completion_tokens'] ?? '?'} · total ${u['total_tokens'] ?? '?'}';
        final ch = (j['choices'] as List?)?.firstOrNull;
        final delta = ch is Map ? ch['delta'] : null;
        if (delta is! Map) continue;
        final t = delta['content'];
        if (t is String && t.isNotEmpty) {
          emitted = true;
          yield AiText(t);
        }
        final tcs = delta['tool_calls'];
        if (tcs is List) {
          for (final tc in tcs) {
            if (tc is! Map) continue;
            final a = acc.putIfAbsent((tc['index'] as num?)?.toInt() ?? 0, () => _Acc());
            final f = tc['function'];
            if (f is Map) {
              if (f['name'] is String) a.name += f['name'] as String;
              if (f['arguments'] is String) {
                a.args.write(f['arguments']);
              } else if (f['arguments'] is Map) {
                a.args.write(jsonEncode(f['arguments']));
              }
            }
          }
        }
      }
      if (!sawData && raw.isNotEmpty) {
        // Respuesta sin streaming (algunos proveedores/modelos): se lee el JSON completo.
        try {
          final j = jsonDecode(raw.toString());
          final msg = ((j['choices'] as List?)?.firstOrNull as Map?)?['message'];
          if (msg is Map) {
            final t = msg['content'];
            if (t is String && t.isNotEmpty) {
              emitted = true;
              yield AiText(t);
            }
            var n = 0;
            for (final tc in (msg['tool_calls'] as List? ?? const [])) {
              final f = tc is Map ? tc['function'] : null;
              if (f is! Map) continue;
              final a = acc.putIfAbsent(n++, () => _Acc());
              a.name += '${f['name']}';
              a.args.write(f['arguments'] is String ? f['arguments'] : jsonEncode(f['arguments'] ?? {}));
            }
          }
        } catch (_) {}
      }
      for (final k in (acc.keys.toList()..sort())) {
        final a = acc[k]!;
        if (a.name.isEmpty) continue;
        Map<String, dynamic> args = {};
        try {
          if (a.args.isNotEmpty) args = Map<String, dynamic>.from(jsonDecode(a.args.toString()) as Map);
        } catch (_) {}
        emitted = true;
        yield AiToolCall(NCall(newCallId(), a.name, args));
      }
      if (usage != null || noTools) yield AiUsage([if (usage != null) usage, if (noTools) 'sin acciones en este modelo'].join(' · '));
      if (!emitted) throw AiError(0, 'Respuesta vacía (sin texto ni acciones)');
    } finally {
      c.close();
    }
  }
}
