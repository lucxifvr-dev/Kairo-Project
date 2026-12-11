import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'types.dart';

export 'types.dart';

class ChatMsg {
  const ChatMsg(this.user, this.text);
  final bool user;
  final String text;
}

/// Parte cruda de la respuesta de Gemini (se reenvía tal cual en llamadas a herramientas).
class GemPart {
  GemPart(this.raw);
  final Map<String, dynamic> raw;
  String? get text => raw['thought'] == true ? null : raw['text'] as String?;
  Map<String, dynamic>? get call =>
      raw['functionCall'] is Map ? Map<String, dynamic>.from(raw['functionCall'] as Map) : null;
}

class GeminiProvider implements LlmProvider {
  GeminiProvider(this.apiKey, this.model);
  final String apiKey;
  String model;
  String? lastUsage;
  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  @override
  String get id => 'gemini';

  static List<Map<String, dynamic>> toContents(List<ChatMsg> h) => [
        for (final m in h)
          {
            'role': m.user ? 'user' : 'model',
            'parts': [
              {'text': m.text}
            ]
          }
      ];

  Future<List<String>> listModels() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse('$_base/models?pageSize=200'));
      req.headers.set('x-goog-api-key', apiKey);
      final res = await req.close();
      final body = await utf8.decodeStream(res);
      if (res.statusCode != 200) throw AiError.fromBody(res.statusCode, body);
      final out = <String>[];
      for (final m in (jsonDecode(body)['models'] as List? ?? const [])) {
        final methods = (m['supportedGenerationMethods'] as List?) ?? const [];
        final name = (m['name'] as String).replaceFirst('models/', '');
        if (methods.contains('generateContent') && !RegExp(r'image|tts|audio|live|embed').hasMatch(name)) out.add(name);
      }
      out.sort();
      return out;
    } finally {
      c.close();
    }
  }

  /// Solo texto (usado por el arnés main_ai.dart).
  Stream<String> stream(List<ChatMsg> history, {String? system}) async* {
    await for (final p in rawRound(toContents(history), system: system)) {
      final t = p.text;
      if (t != null) yield t;
    }
  }

  List<Map<String, dynamic>> _toGemini(List<NMsg> convo) {
    final out = <Map<String, dynamic>>[];
    var lastImg = -1, imgTurn = -1;
    for (var i = 0; i < convo.length; i++) {
      if (convo[i].role == 'tool' && convo[i].image != null) lastImg = i;
    }
    for (var i = 0; i < convo.length; i++) {
      final m = convo[i];
      if (m.role == 'user') {
        out.add({'role': 'user', 'parts': [{'text': m.text}]});
      } else if (m.role == 'assistant') {
        // Gemini 3 exige una firma en la primera acción de cada turno. Si ese turno lo generó otra IA (relevo a mitad de
        // tarea) no existe, y sin este valor de Google responde 400 «Petición rechazada».
        final parts = (m.rawFrom == 'gemini' && m.raw is List)
            ? m.raw as List
            : [
                if (m.text.isNotEmpty) {'text': m.text},
                for (final (n, k) in m.calls.indexed)
                  {
                    'functionCall': {'name': k.name, 'args': k.args},
                    if (n == 0) 'thoughtSignature': 'skip_thought_signature_validator',
                  },
              ];
        if (parts.isNotEmpty) out.add({'role': 'model', 'parts': parts});
      } else {
        Object resp;
        try {
          resp = jsonDecode(m.text);
        } catch (_) {
          resp = {'result': m.text};
        }
        final part = {'functionResponse': {'name': m.name, 'response': resp is Map ? resp : {'result': resp}}};
        final last = out.isEmpty ? null : out.last;
        final lp = last == null ? null : last['parts'] as List;
        if (last != null && last['role'] == 'user' && lp!.first is Map && (lp.first as Map).containsKey('functionResponse')) {
          lp.add(part);
        } else {
          out.add({'role': 'user', 'parts': [part]});
        }
        if (i == lastImg) imgTurn = out.length - 1;
      }
    }
    // Solo la última captura viaja a la IA (las anteriores costarían tokens en cada ronda).
    if (imgTurn >= 0) {
      out.insert(imgTurn + 1, {
        'role': 'user',
        'parts': [
          {'text': 'Captura de pantalla (resultado de screen_capture):'},
          {'inlineData': {'mimeType': 'image/jpeg', 'data': convo[lastImg].image}},
        ],
      });
    }
    return out;
  }

  @override
  Stream<AiEvent> round(List<NMsg> convo, {String? system, List<Map<String, dynamic>>? tools}) async* {
    final raws = <Map<String, dynamic>>[];
    await for (final p in rawRound(_toGemini(convo), system: system, tools: tools)) {
      raws.add(p.raw);
      final t = p.text;
      if (t != null) yield AiText(t);
      final c = p.call;
      if (c != null) {
        yield AiToolCall(NCall(newCallId(), '${c['name']}', c['args'] is Map ? Map<String, dynamic>.from(c['args'] as Map) : {}));
      }
    }
    if (lastUsage != null) yield AiUsage(lastUsage!);
    yield AiRaw(raws, 'gemini');
  }

  Stream<GemPart> rawRound(List<Map<String, dynamic>> contents, {String? system, List<Map<String, dynamic>>? tools}) async* {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.postUrl(Uri.parse('$_base/models/$model:streamGenerateContent?alt=sse'));
      req.headers.set('x-goog-api-key', apiKey);
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'contents': contents,
        if (system != null) 'systemInstruction': {'parts': [{'text': system}]},
        if (tools != null && tools.isNotEmpty) 'tools': [{'functionDeclarations': tools}],
      })));
      final res = await req.close();
      if (res.statusCode != 200) {
        final ra = int.tryParse(res.headers.value('retry-after') ?? '');
        throw AiError.fromBody(res.statusCode, await utf8.decodeStream(res), ra == null ? null : Duration(seconds: ra));
      }

      final seen = StringBuffer();
      var finish = '', block = '';
      var emitted = false, sawData = false;
      List<Map<String, dynamic>> handle(dynamic j) {
        final out = <Map<String, dynamic>>[];
        if (j is! Map) return out;
        final u = j['usageMetadata'];
        if (u is Map) {
          lastUsage = 'entrada ${u['promptTokenCount'] ?? '?'} · salida ${u['candidatesTokenCount'] ?? '?'} · total ${u['totalTokenCount'] ?? '?'}';
        }
        final pf = j['promptFeedback'];
        if (pf is Map && pf['blockReason'] != null) block = '${pf['blockReason']}';
        final cand = (j['candidates'] as List?)?.firstOrNull;
        if (cand is Map) {
          if (cand['finishReason'] != null) finish = '${cand['finishReason']}';
          for (final p in ((cand['content'] as Map?)?['parts'] as List?) ?? const []) {
            if (p is Map) out.add(Map<String, dynamic>.from(p));
          }
        }
        return out;
      }

      await for (final line in res.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.startsWith('data:')) {
          sawData = true;
          for (final p in handle(jsonDecode(line.substring(5).trim()))) {
            emitted = true;
            yield GemPart(p);
          }
        } else if (seen.length < 4000) {
          seen.writeln(line);
        }
      }
      if (!sawData && seen.isNotEmpty) {
        try {
          final j = jsonDecode(seen.toString());
          for (final it in (j is List ? j : [j])) {
            for (final p in handle(it)) {
              emitted = true;
              yield GemPart(p);
            }
          }
        } catch (_) {}
      }
      if (!emitted) {
        final raw = seen.toString().replaceAll(RegExp(r'\s+'), ' ');
        throw AiError(0, 'Respuesta vacía (finishReason=${finish.isEmpty ? '-' : finish}, bloqueo=${block.isEmpty ? '-' : block}, datos=${sawData ? 'sí' : 'no'}${raw.isEmpty ? '' : ', cuerpo=${raw.length > 300 ? raw.substring(0, 300) : raw}'})');
      }
    } finally {
      c.close();
    }
  }
}
