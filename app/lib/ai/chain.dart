import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../net/stores.dart';
import 'gemini.dart';
import 'openai_compat.dart';
import 'secure.dart';
import '../app_paths.dart';
export 'types.dart' show AiError;

class ProviderCfg {
  ProviderCfg(this.id, this.name, this.kind, this.baseUrl, {this.needsKey = true, this.needsAccount = false, this.enabled = true});
  final String id, name, kind, baseUrl;
  final bool needsKey, needsAccount;
  bool enabled;
}

class ProviderState {
  String status = 'Sin configurar';
  DateTime? until;
  int today = 0, month = 0;
  String day = '', monthKey = '';
  bool? tools; // ¿el modelo elegido admite acciones? (null = sin probar)
  String note = '';
  DateTime? checked; // última comprobación real (red) con éxito o fallo
  int fails = 0; // fallos reales hoy
  String lastError = '';
  final lat = <int>[]; // últimas latencias (ms) hasta la primera respuesta
  Map<String, int> days = {}; // peticiones por día (últimos 14)
  int get avgMs => lat.isEmpty ? 0 : lat.reduce((a, b) => a + b) ~/ lat.length;
  bool get usable => status == 'Disponible' || status == 'Solo texto';
}

/// Cadena de IAs en orden, con cambio automático al fallar o alcanzar el límite.
/// Claves, modelos y capacidades: almacén seguro (ai_<id>_key / _model / _acct / _tools).
class AiChain {
  static final _st = SerialStorage();
  /// Herramientas reales de la app para probar los modelos (las pone el anfitrión).
  List<Map<String, dynamic>>? probeTools;
  final cfgs = ValueNotifier<List<ProviderCfg>>([]);
  final states = ValueNotifier<Map<String, ProviderState>>({});
  late File _f;
  bool _loaded = false;

  static List<ProviderCfg> _defaults() => [
        ProviderCfg('gemini', 'Gemini', 'gemini', ''),
        ProviderCfg('groq', 'Groq', 'openai', 'https://api.groq.com/openai/v1'),
        ProviderCfg('mistral', 'Mistral', 'openai', 'https://api.mistral.ai/v1'),
        ProviderCfg('openrouter', 'OpenRouter', 'openai', 'https://openrouter.ai/api/v1'),
        ProviderCfg('nvidia', 'NVIDIA', 'openai', 'https://integrate.api.nvidia.com/v1'),
        ProviderCfg('cohere', 'Cohere', 'openai', 'https://api.cohere.ai/compatibility/v1'),
        ProviderCfg('zai', 'Z.ai (GLM)', 'openai', 'https://api.z.ai/api/paas/v4'),
        ProviderCfg('cloudflare', 'Cloudflare', 'openai', 'https://api.cloudflare.com/client/v4/accounts/{ACCOUNT_ID}/ai/v1', needsAccount: true),
        // Sin cuenta ni clave: 1 respuesta cada 45 s. Es el penúltimo recurso, antes de la IA local.
        ProviderCfg('pollinations', 'Pollinations (sin clave)', 'openai', 'https://text.pollinations.ai/openai', needsKey: false),
        ProviderCfg('ollama', 'IA local (Ollama)', 'openai', 'http://localhost:11434/v1', needsKey: false),
      ];

  ProviderState _s(String id) => states.value.putIfAbsent(id, () => ProviderState());
  void _notify() => states.value = {...states.value};
  ProviderCfg _cfg(String id) => cfgs.value.firstWhere((c) => c.id == id);

  String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  String _month() {
    final n = DateTime.now();
    return '${n.year}-${n.month}';
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final base = appDataBase;
    final dir = Directory('$base${Platform.pathSeparator}Kairo');
    await dir.create(recursive: true);
    _f = File('${dir.path}${Platform.pathSeparator}ai_chain.json');
    var saved = <String, dynamic>{};
    if (await _f.exists()) {
      try {
        saved = jsonDecode(await _f.readAsString()) as Map<String, dynamic>;
      } catch (_) {}
    }
    final defs = _defaults();
    final order = ((saved['order'] as List?) ?? const []).map((e) => '$e').toList();
    final en = (saved['enabled'] as Map?) ?? {};
    final list = <ProviderCfg>[
      for (final id in order) ...defs.where((d) => d.id == id),
      ...defs.where((d) => !order.contains(d.id)),
    ];
    // Una IA recién añadida a Kairo entra antes de Pollinations, que es mucho más lenta.
    final pol = list.indexWhere((c) => c.id == 'pollinations'), cf = list.indexWhere((c) => c.id == 'cloudflare');
    if (pol >= 0 && cf > pol && (await _st.read(key: 'ai_cloudflare_model') ?? '').isEmpty) list.insert(pol, list.removeAt(cf));
    final o = list.indexWhere((c) => c.id == 'ollama');
    if (o >= 0) list.add(list.removeAt(o)); // la IA local siempre queda como último recurso
    // La IA sin clave funciona desde el primer momento, sin configurar nada.
    if ((await _st.read(key: 'ai_pollinations_model') ?? '').isEmpty) {
      await _st.write(key: 'ai_pollinations_model', value: 'openai-fast');
      await _st.write(key: 'ai_pollinations_tools', value: 'v2:1');
    }
    for (final c in list) {
      if (en[c.id] == false) c.enabled = false;
    }
    cfgs.value = list;
    for (final k in ['key', 'model', 'acct', 'tools', 'manual']) {
      await _st.delete(key: 'ai_ollamacloud_$k'); // Ollama Cloud y Hugging Face quitaron su uso gratuito
      await _st.delete(key: 'ai_huggingface_$k');
    }
    final us = (saved['usage'] as Map?) ?? {};
    for (final c in list) {
      final u = us[c.id];
      final s = _s(c.id);
      if (u is Map) {
        s.day = '${u['day'] ?? ''}';
        s.monthKey = '${u['monthKey'] ?? ''}';
        s.today = (u['today'] as num?)?.toInt() ?? 0;
        s.month = (u['month'] as num?)?.toInt() ?? 0;
        s.fails = (u['fails'] as num?)?.toInt() ?? 0;
        if (u['days'] is Map) s.days = {for (final e in (u['days'] as Map).entries) '${e.key}': (e.value as num).toInt()};
        if (u['lat'] is List) s.lat.addAll([for (final x in u['lat'] as List) (x as num).toInt()]);
      }
      _roll(s);
    }
    await refresh();
  }

  void _roll(ProviderState s) {
    if (s.day != _today()) {
      s.day = _today();
      s.today = 0;
      s.fails = 0;
    }
    if (s.monthKey != _month()) {
      s.monthKey = _month();
      s.month = 0;
    }
  }

  Future<void> _save() async {
    await _f.writeAsString(jsonEncode({
      'order': [for (final c in cfgs.value) c.id],
      'enabled': {for (final c in cfgs.value) c.id: c.enabled},
      'usage': {
        for (final c in cfgs.value)
          c.id: {
            'day': _s(c.id).day, 'today': _s(c.id).today, 'monthKey': _s(c.id).monthKey, 'month': _s(c.id).month,
            'fails': _s(c.id).fails, 'days': _s(c.id).days, 'lat': _s(c.id).lat,
          }
      },
    }));
  }

  /// Solo recalcula lo que se sabe sin red. NUNCA marca una IA como disponible:
  /// eso solo lo hace una comprobación real ([check]) o una respuesta real.
  Future<void> refresh() async {
    for (final c in cfgs.value) {
      final s = _s(c.id);
      final t = await _st.read(key: 'ai_${c.id}_tools');
      s.tools = t == 'v2:1' ? true : (t == 'v2:0' ? false : null);
      if (!await _configured(c)) {
        s.status = 'Sin configurar';
        s.until = null;
      } else if (s.status == 'Sin configurar') {
        s.status = 'Sin comprobar';
      }
    }
    _notify();
  }

  Future<bool> _configured(ProviderCfg c) async {
    final key = await _st.read(key: 'ai_${c.id}_key');
    final model = await _st.read(key: 'ai_${c.id}_model');
    final acct = c.needsAccount ? (await _st.read(key: 'ai_${c.id}_acct') ?? '') : 'x';
    return (model ?? '').isNotEmpty && (!c.needsKey || (key ?? '').isNotEmpty) && acct.isNotEmpty;
  }

  bool _checking = false;
  final _upgraded = <String>{}; // IAs a las que ya se les buscó un modelo mejor en esta sesión

  /// Comprueba todas las IAs activadas, de verdad, por la red.
  /// full=false: solo conexión, clave y modelo (sin gastar tokens).
  /// full=true: además una conversación de prueba con las herramientas reales de Kairo.
  Future<Map<String, String>> checkAll({bool full = false}) async {
    final out = <String, String>{};
    if (_checking) return out;
    _checking = true;
    try {
      for (final c in [...cfgs.value]) {
        if (!c.enabled) continue;
        out[c.id] = await check(c.id, full: full);
      }
    } finally {
      _checking = false;
    }
    return out;
  }

  void _set(ProviderCfg c, String status, String note, {Duration? wait}) {
    final s = _s(c.id);
    s.status = status;
    s.note = note;
    s.checked = DateTime.now();
    s.until = wait == null ? null : DateTime.now().add(wait);
    _notify();
  }

  /// Clasifica un fallo de red/HTTP en un estado comprensible y deja la IA en espera lo justo.
  String _failState(ProviderCfg c, Object e) {
    if (e is AiError) {
      switch (e.status) {
        case 401 || 403:
          _set(c, 'Clave no válida', e.friendly, wait: const Duration(hours: 1));
        case 402 || 429:
          _set(c, 'En espera (límite alcanzado)', e.friendly, wait: e.retryAfter ?? const Duration(minutes: 2));
        case 404:
          _set(c, 'Modelo no encontrado', e.friendly, wait: const Duration(minutes: 10));
        case >= 500:
          _cooldown(c, const Duration(minutes: 1), 'En espera (servicio saturado)');
          _s(c.id).note = e.friendly;
          _notify();
        default:
          _set(c, 'Error', e.friendly, wait: const Duration(minutes: 1));
      }
    } else if (e is SocketException || e is HandshakeException || e is HttpException) {
      final local = c.baseUrl.contains('localhost') || c.baseUrl.contains('127.0.0.1');
      _set(c, local ? 'Apagada' : 'Sin conexión',
          local ? 'Ollama no está abierto en esta PC. Ábrelo y vuelve a comprobar.' : 'No se pudo conectar con el servicio (¿internet?).',
          wait: const Duration(minutes: 2));
    } else if (e is TimeoutException) {
      _set(c, 'Sin respuesta', 'El servicio tardó demasiado en responder.', wait: const Duration(minutes: 1));
    } else {
      _set(c, 'Error', 'Error inesperado: ${e.runtimeType}', wait: const Duration(minutes: 1));
    }
    return _s(c.id).status;
  }

  /// Comprobación real de una IA. Nunca ejecuta acciones en el PC.
  Future<String> check(String id, {bool full = false}) async {
    final c = _cfg(id);
    final s = _s(id);
    if (!await _configured(c)) {
      _set(c, 'Sin configurar', c.needsKey ? 'Falta la clave o el modelo.' : 'Falta elegir un modelo.');
      return s.status;
    }
    final key = await _st.read(key: 'ai_${id}_key');
    final model = (await _st.read(key: 'ai_${id}_model'))!;
    s.status = 'Comprobando…';
    s.note = '';
    _notify();
    // 1) Conexión + clave: listar modelos no gasta tokens.
    try {
      final l = await listModels(id).timeout(const Duration(seconds: 12));
      if (l.isNotEmpty && !l.contains(model) && !l.contains('models/$model')) {
        // El proveedor retiró el modelo: se busca y se prueba otro automáticamente.
        s.status = 'Comprobando…';
        s.note = '$model ya no existe; buscando otro modelo…';
        _notify();
        final r = await autoPick(id, (t) {
          s.note = t;
          _notify();
        });
        if ((s.status == 'Disponible' || s.status == 'Solo texto') && s.checked != null &&
            DateTime.now().difference(s.checked!).inSeconds < 5) {
          s.note = 'El modelo $model fue retirado. $r';
          _notify();
          return s.status;
        }
        if (r.startsWith('El proveedor está limitando')) {
          _set(c, 'En espera (límite alcanzado)', 'La clave es válida, pero tu cuenta tiene el límite agotado ahora mismo. $r', wait: const Duration(minutes: 15));
        } else {
          _set(c, 'Modelo no encontrado', 'El modelo $model fue retirado y no se encontró otro que funcione. $r', wait: const Duration(minutes: 10));
        }
        return s.status;
      }
    } catch (e) {
      return _failState(c, e);
    }
    // Un modelo diminuto elegido solo (no a mano) se cambia por uno mejor: usaba herramientas que nadie había pedido.
    final size = modelSize(model);
    if (size != null && size < 7 && c.id != 'ollama' && await _st.read(key: 'ai_${id}_manual') != '1' && !_upgraded.contains(id)) {
      _upgraded.add(id);
      s.note = await autoPick(id, (t) {
        s.note = t;
        _notify();
      });
      if (s.status != 'Comprobando…') return s.status;
    }
    final known = await _st.read(key: 'ai_${id}_tools');
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // límites por segundo (p. ej. Mistral)
    if (!full && (known == 'v2:1' || known == 'v2:0')) {
      _set(c, known == 'v2:1' ? 'Disponible' : 'Solo texto',
          known == 'v2:1' ? 'Conexión y clave correctas · $model admite acciones.' : 'Conexión correcta · $model no admite acciones (solo responde).');
      return s.status;
    }
    // 2) Prueba completa: pide una acción real, recibe el resultado simulado y debe contestar.
    try {
      final r = await _probeFull(c, key, model);
      await _st.write(key: 'ai_${id}_tools', value: r.tool ? 'v2:1' : 'v2:0');
      s.tools = r.tool;
      _set(c, r.tool ? 'Disponible' : 'Solo texto', r.detail);
    } catch (e) {
      return _failState(c, e);
    }
    return s.status;
  }

  /// Conversación de prueba de 2 turnos con TODAS las herramientas reales de Kairo:
  /// 1) «Pon el volumen al 20 %» → debe llamar set_volume con percent=20;
  /// 2) se le devuelve un resultado (sin ejecutar nada) → debe responder con texto.
  /// Así se comprueba también que el proveedor acepta el historial con resultados de herramientas.
  Future<({bool tool, String detail})> _probeFull(ProviderCfg c, String? key, String model) async {
    final p = await _make(c, key, model);
    final tools = probeTools ?? const <Map<String, dynamic>>[];
    const sys = 'Eres Kairo y controlas el PC solo mediante herramientas: para cualquier acción debes llamar a la herramienta correspondiente. Responde en español.';
    final convo = [NMsg.user('Pon el volumen del PC al 20 %.')];
    final calls = <NCall>[];
    final text = StringBuffer();
    Object? raw;
    String? rawFrom;
    final t0 = DateTime.now();
    await for (final e in p.round(convo, system: sys, tools: tools.isEmpty ? null : tools).timeout(const Duration(seconds: 60))) {
      if (e is AiToolCall) calls.add(e.call);
      if (e is AiText) text.write(e.text);
      if (e is AiRaw) {
        raw = e.parts;
        rawFrom = e.from;
      }
    }
    final ms = DateTime.now().difference(t0).inMilliseconds;
    final noTools = p is OpenAiCompat && p.noTools;
    final vol = calls.where((k) => k.name == 'set_volume').firstOrNull;
    final pct = vol == null ? null : num.tryParse('${vol.args['percent']}');
    if (noTools || tools.isEmpty || vol == null || pct == null || (pct - 20).abs() > 1) {
      if (text.isEmpty && calls.isEmpty) throw AiError(0, 'Respuesta vacía');
      final why = noTools
          ? 'el modelo rechaza herramientas'
          : vol == null
              ? (calls.isEmpty ? 'respondió sin usar la herramienta' : 'usó la herramienta equivocada (${calls.first.name})')
              : 'puso un valor incorrecto ($pct)';
      return (tool: false, detail: 'Responde (${ms} ms) pero no sirve para acciones: $why. Solo texto.');
    }
    // Segundo turno con el resultado de la herramienta.
    convo
      ..add(NMsg.assistant(text.toString(), calls: calls, raw: raw, rawFrom: rawFrom))
      ..addAll([for (final k in calls) NMsg.tool(k.id, k.name, '{"ok":true,"message":"Volumen fijado al 20 %"}')]);
    final fin = StringBuffer();
    await for (final e in p.round(convo, system: sys, tools: tools).timeout(const Duration(seconds: 60))) {
      if (e is AiText) fin.write(e.text);
    }
    if (fin.toString().trim().isEmpty) {
      return (tool: true, detail: 'Llama bien a las acciones (${ms} ms), pero no confirmó el resultado con texto.');
    }
    return (tool: true, detail: 'Prueba completa superada: pidió set_volume(20) en $ms ms y confirmó el resultado.');
  }

  Future<void> setKey(String id, String key) async {
    if (key.isEmpty) {
      await _st.delete(key: 'ai_${id}_key');
    } else {
      await _st.write(key: 'ai_${id}_key', value: key);
    }
    _s(id).until = null;
    await refresh();
  }

  Future<void> setAccount(String id, String v) async {
    await _st.write(key: 'ai_${id}_acct', value: v.trim());
    _s(id).until = null;
    await refresh();
  }

  Future<bool> hasKey(String id) async => (await _st.read(key: 'ai_${id}_key') ?? '').isNotEmpty;
  Future<String?> getAccount(String id) => _st.read(key: 'ai_${id}_acct');

  Future<void> setModel(String id, String model) async {
    await _st.write(key: 'ai_${id}_model', value: model);
    await _st.write(key: 'ai_${id}_manual', value: '1'); // elección del usuario: no se sustituye sola
    await _st.delete(key: 'ai_${id}_tools'); // capacidad desconocida hasta probar
    _s(id).until = null;
    await refresh();
  }

  Future<String?> getModel(String id) => _st.read(key: 'ai_${id}_model');

  /// Claves, modelos y orden para sincronizarlos con el móvil (solo viajan por el canal vinculado).
  Future<Map<String, Object?>> exportCfg() async => {
        'order': [for (final c in cfgs.value) c.id],
        'providers': [
          for (final c in cfgs.value)
            if (c.id != 'ollama')
              {
                'id': c.id,
                'enabled': c.enabled,
                'key': await _st.read(key: 'ai_${c.id}_key') ?? '',
                'model': await _st.read(key: 'ai_${c.id}_model') ?? '',
              }
        ],
      };

  /// Recibe la configuración del PC (móvil). La IA local (Ollama) queda desactivada: apunta al PC.
  Future<void> importCfg(Map<String, dynamic> j) async {
    await load();
    for (final p in (j['providers'] as List? ?? const [])) {
      if (p is! Map) continue;
      final id = '${p['id']}';
      if (!cfgs.value.any((c) => c.id == id)) continue;
      final key = '${p['key'] ?? ''}', model = '${p['model'] ?? ''}';
      if (key.isNotEmpty) await _st.write(key: 'ai_${id}_key', value: key);
      if (model.isNotEmpty) {
        await _st.write(key: 'ai_${id}_model', value: model);
        await _st.write(key: 'ai_${id}_manual', value: '1');
      }
      _cfg(id).enabled = p['enabled'] != false;
      _s(id).until = null;
    }
    final order = [for (final e in (j['order'] as List? ?? const [])) '$e'];
    final list = [...cfgs.value];
    list.sort((a, b) {
      final ia = order.indexOf(a.id), ib = order.indexOf(b.id);
      return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
    });
    final o = list.indexWhere((c) => c.id == 'ollama');
    if (o >= 0) {
      final ol = list.removeAt(o);
      ol.enabled = false;
      list.add(ol);
    }
    cfgs.value = list;
    await _save();
    await refresh();
  }

  Future<void> setEnabled(String id, bool v) async {
    _cfg(id).enabled = v;
    cfgs.value = [...cfgs.value];
    await _save();
  }

  Future<void> move(String id, int delta) async {
    final l = [...cfgs.value];
    final i = l.indexWhere((c) => c.id == id), j = i + delta;
    if (i < 0 || j < 0 || j >= l.length) return;
    l.insert(j, l.removeAt(i));
    cfgs.value = l;
    await _save();
  }

  Future<String> _base(ProviderCfg c) async {
    if (!c.needsAccount) return c.baseUrl;
    return c.baseUrl.replaceAll('{ACCOUNT_ID}', await _st.read(key: 'ai_${c.id}_acct') ?? '');
  }

  Future<LlmProvider> _make(ProviderCfg c, String? key, String model) async =>
      c.kind == 'gemini' ? GeminiProvider(key!, model) : OpenAiCompat(c.id, await _base(c), key, model);

  Future<List<String>> _cfModels(String acct, String token) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse('https://api.cloudflare.com/client/v4/accounts/$acct/ai/models/search?per_page=100'));
      req.headers.set('Authorization', 'Bearer $token');
      final res = await req.close();
      final body = await utf8.decodeStream(res);
      if (res.statusCode != 200) throw AiError.fromBody(res.statusCode, body);
      final out = <String>[], withTools = <String>[];
      for (final m in (jsonDecode(body)['result'] as List? ?? const [])) {
        final n = '${m['name']}';
        final task = m['task'] is Map ? '${m['task']['name']}' : 'Text Generation';
        if (n.startsWith('@cf/') && task.toLowerCase().contains('text generation')) {
          out.add(n);
          final props = m['properties'];
          if (props is List && props.any((p) => p is Map && p['property_id'] == 'function_calling' && '${p['value']}' == 'true')) {
            withTools.add(n);
          }
        }
      }
      final r = withTools.isNotEmpty ? withTools : out;
      r.sort();
      return r;
    } finally {
      c.close();
    }
  }

  Future<List<String>> listModels(String id) async {
    final c = _cfg(id);
    final key = await _st.read(key: 'ai_${id}_key');
    if (c.needsKey && (key ?? '').isEmpty) throw AiError(0, 'Falta la clave');
    if (c.needsAccount) {
      final a = await _st.read(key: 'ai_${id}_acct') ?? '';
      if (a.isEmpty) throw AiError(0, 'Falta el ID de cuenta');
      return _cfModels(a, key!);
    }
    return c.kind == 'gemini' ? GeminiProvider(key!, '').listModels() : OpenAiCompat(id, c.baseUrl, key, '').listModels();
  }

  /// Tamaño del modelo en miles de millones de parámetros según su nombre («qwen2.5-7b» → 7), o null.
  static double? modelSize(String m) {
    final l = [for (final x in RegExp(r'(?<![\d.a-z])(\d+(?:\.\d+)?)b(?![a-z])').allMatches(m.toLowerCase())) double.parse(x[1]!)];
    return l.isEmpty ? null : l.reduce((a, b) => a > b ? a : b);
  }

  /// Puntúa un modelo para elegirlo solo. Los diminutos quedan al final: confunden una charla con órdenes.
  static int scoreModel(String m, {String provider = ''}) {
    final s = m.toLowerCase();
    var n = 0;
    // Cloudflare reparte 10.000 «neuronas» al día: primero los buenos que menos gastan por mensaje.
    if (provider == 'cloudflare') {
      const best = ['glm-4.7-flash', 'qwen3-30b-a3b', 'gemma-4-26b', 'glm-5.3-flash', 'gpt-oss-20b', 'gpt-oss-120b'];
      final i = best.indexWhere(s.contains);
      if (i >= 0) return 30 - i;
    }
    if (provider == 'zai') return 30 - OpenAiCompat.zaiFree.indexOf(s);
    final b = modelSize(s);
    if (b != null) n += b < 7 ? -8 : b < 14 ? -1 : b < 60 ? 1 : 2;
    // Mistral gratis: los modelos grandes responden «límite agotado» siempre; Ministral y Codestral sí funcionan.
    if (provider == 'mistral') {
      if (s.contains('ministral')) return 20 + (b ?? 0).round() ~/ 2 + (s.contains('latest') ? 1 : 0);
      if (s.contains('codestral') && !s.contains('mamba')) return 15;
    }
    if (RegExp(r'coder|code|math|safety|roleplay|uncensored').hasMatch(s)) n -= 2;
    if (RegExp(r'gpt-oss|llama-?3\.[123]|llama-?4|qwen|mistral-(large|medium|small)|gemini.*flash|deepseek-v[34]|kimi|glm|nemotron|command-(a|r)').hasMatch(s)) n += 3;
    if (s.contains('instruct') || s.contains('flash')) n += 1;
    if (RegExp(r'preview|exp|beta|vision|thinking|reason|r1').hasMatch(s)) n -= 2;
    return n;
  }

  /// Prueba con la orden real "pon el volumen al 20 %" y las herramientas reales de la app.
  /// Solo mira si el modelo pide la herramienta correcta; nunca ejecuta nada.
  Future<({bool tool, bool text})> _probe(ProviderCfg c, String? key, String model) async {
    final p = await _make(c, key, model);
    final real = probeTools != null;
    var tool = false, text = false;
    await for (final e in p
        .round([NMsg.user(real ? 'Pon el volumen del PC al 20 %.' : 'Dime la hora actual usando la herramienta get_time.')],
            system: real
                ? 'Eres Kairo y controlas el PC solo mediante herramientas: para cualquier acción debes llamar a la herramienta correspondiente.'
                : 'Para saber la hora debes llamar a la herramienta get_time.',
            tools: probeTools ??
                [
                  {'name': 'get_time', 'description': 'Devuelve la hora actual del PC.'}
                ])
        .timeout(const Duration(seconds: 45))) {
      if (e is AiToolCall && (real ? (e.call.name == 'set_volume' && e.call.args['percent'] != null) : e.call.name == 'get_time')) {
        tool = true;
      }
      if (e is AiText && e.text.trim().isNotEmpty) text = true;
    }
    if (p is OpenAiCompat && p.noTools) tool = false;
    return (tool: tool, text: text);
  }

  /// Prueba los modelos más prometedores con una orden de herramienta y elige el primero que
  /// responde Y admite acciones; si ninguno las admite, el primero que responde (solo texto).
  Future<String> autoPick(String id, void Function(String) say) async {
    final c = _cfg(id);
    say('Cargando modelos…');
    final all = await listModels(id);
    if (all.isEmpty) return 'No hay modelos disponibles para esta clave.';
    final cands = [...all]..sort((a, b) {
        final d = scoreModel(b, provider: id).compareTo(scoreModel(a, provider: id));
        return d != 0 ? d : a.compareTo(b);
      });
    final key = await _st.read(key: 'ai_${id}_key');
    final take = cands.take(6).toList();
    String? textOnly;
    var limited = 0;
    var lastLimit = '', lastErr = '';
    for (var i = 0; i < take.length; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 1500)); // respeta límites por segundo
      final m = take[i];
      say('Probando $m (${i + 1}/${take.length})…');
      ({bool tool, bool text}) r;
      try {
        final f = await _probeFull(c, key, m);
        r = (tool: f.tool, text: true);
      } on AiError catch (e) {
        if (e.status == 429) {
          // Límite por segundo o por modelo: se espera un poco y se prueba el siguiente candidato.
          limited++;
          lastLimit = e.message;
          final w = e.retryAfter ?? const Duration(seconds: 3);
          await Future<void>.delayed(w > const Duration(seconds: 4) ? const Duration(seconds: 4) : w);
          continue;
        }
        if (e.status == 401 || e.status == 403) return 'Clave no válida: ${e.message}';
        if (e.status == 402) lastLimit = e.message.isEmpty ? 'payment' : 'payment: ${e.message}';
        lastErr = e.friendly;
        continue;
      } catch (_) {
        continue;
      }
      if (r.tool) {
        await _st.write(key: 'ai_${id}_model', value: m);
        await _st.delete(key: 'ai_${id}_manual');
        await _st.write(key: 'ai_${id}_tools', value: 'v2:1');
        _set(c, 'Disponible', 'Elegido $m: prueba completa con acciones superada.');
        await refresh();
        return 'Elegido $m (admite acciones del PC).';
      }
      if (r.text && textOnly == null) textOnly = m;
    }
    if (textOnly != null) {
      await _st.write(key: 'ai_${id}_model', value: textOnly);
      await _st.delete(key: 'ai_${id}_manual');
      await _st.write(key: 'ai_${id}_tools', value: 'v2:0');
      _set(c, 'Solo texto', 'Elegido $textOnly: responde, pero no admite acciones.');
      await refresh();
      return 'Elegido $textOnly (solo texto: esta IA no podrá controlar el PC).';
    }
    if (RegExp(r'balance|recharge|payment|credit', caseSensitive: false).hasMatch(lastLimit)) {
      return 'La clave funciona, pero este proveedor pide saldo para los modelos probados. No hace falta pagar: puedes usar otra IA gratuita.';
    }
    if (limited > 0) return 'El proveedor está limitando las peticiones ahora mismo ($limited de ${take.length} modelos): $lastLimit';
    return 'Ningún modelo probado respondió${lastErr.isEmpty ? '; revisa la clave o prueba otro proveedor.' : ': $lastErr'}';
  }

  /// Al abrir la app: de la primera a la última IA, configura sola las que tienen credenciales
  /// pero aún no tienen modelo comprobado. Si el modelo actual (no elegido a mano) no llama
  /// bien a las herramientas, busca otro.
  Future<void> autoConfigureAll() async {
    await Future<void>.delayed(const Duration(seconds: 3)); // deja que la ventana arranque primero
    for (final c in [...cfgs.value]) {
      if (!c.enabled) continue;
      final key = await _st.read(key: 'ai_${c.id}_key');
      final acct = c.needsAccount ? (await _st.read(key: 'ai_${c.id}_acct') ?? '') : 'x';
      if ((c.needsKey && (key ?? '').isEmpty) || acct.isEmpty) continue;
      final model = await _st.read(key: 'ai_${c.id}_model');
      final tools = await _st.read(key: 'ai_${c.id}_tools');
      if ((model ?? '').isNotEmpty && (tools == 'v2:1' || tools == 'v2:0')) continue;
      final manual = await _st.read(key: 'ai_${c.id}_manual') == '1';
      final s = _s(c.id);
      void say(String t) {
        s.note = t;
        _notify();
      }

      try {
        if ((model ?? '').isNotEmpty) {
          say('Comprobando $model…');
          final r = await _probe(c, key, model!);
          if (r.tool || manual) {
            await _st.write(key: 'ai_${c.id}_tools', value: r.tool ? 'v2:1' : 'v2:0');
            s.note = r.tool ? 'Modelo $model: admite acciones.' : 'Modelo $model: solo texto.';
            await refresh();
          } else {
            say('$model no llama bien a las acciones; buscando otro…');
            s.note = await autoPick(c.id, say);
          }
        } else {
          s.note = await autoPick(c.id, say);
        }
      } on AiError catch (e) {
        s.note = e.friendly;
      } catch (_) {
        s.note = 'No disponible ahora (¿IA apagada o sin conexión?).';
      }
      _notify();
    }
    await checkAll(); // estado real de todas (sin gastar tokens si ya se conoce su capacidad)
  }

  final _retry = <String, Timer>{};

  void _cooldown(ProviderCfg c, Duration d, String status) {
    final s = _s(c.id);
    s.until = DateTime.now().add(d);
    s.status = status;
    s.checked = DateTime.now();
    _notify();
    // Al acabar la espera se vuelve a comprobar sola (sin gastar tokens): así no se queda en rojo por un fallo pasajero.
    _retry[c.id]?.cancel();
    if (status.contains('límite')) return; // un cupo agotado no se ve sin gastar una petición: se sabrá al usarla
    _retry[c.id] = Timer(d + const Duration(seconds: 1), () {
      if (s.status == status && c.enabled) unawaited(check(c.id).then((_) {}, onError: (Object _) {}));
    });
  }

  void _fail(ProviderCfg c, AiError e) {
    _s(c.id).note = e.friendly; // el motivo real, no el texto de la última comprobación buena
    if (e.status == 429 || e.status == 402) {
      _cooldown(c, e.retryAfter ?? const Duration(minutes: 2), 'En espera (límite alcanzado)');
    } else if (e.status == 413) {
      _cooldown(c, e.retryAfter ?? const Duration(seconds: 20), 'En espera (límite alcanzado)'); // mensaje grande: otra IA lo atiende
    } else if (e.status == 401 || e.status == 403) {
      _cooldown(c, const Duration(hours: 1), 'Clave no válida');
    } else if (e.status == 404) {
      _cooldown(c, const Duration(minutes: 10), 'Modelo no encontrado');
    } else if (e.status == 400) {
      _cooldown(c, const Duration(minutes: 1), 'Petición rechazada');
    } else if (e.status >= 500) {
      _cooldown(c, const Duration(minutes: 1), 'En espera (servicio saturado)');
    } else {
      _cooldown(c, const Duration(seconds: 30), 'Error temporal');
    }
  }

  Future<void> _count(ProviderCfg c) async {
    final s = _s(c.id);
    _roll(s);
    s.today++;
    s.month++;
    s.days[_today()] = (s.days[_today()] ?? 0) + 1;
    if (s.days.length > 14) {
      final k = s.days.keys.toList()..sort();
      for (final x in k.take(s.days.length - 14)) {
        s.days.remove(x);
      }
    }
    s.status = s.tools == false ? 'Solo texto' : 'Disponible';
    s.checked = DateTime.now();
    s.until = null;
    _notify();
    await _save();
  }

  bool _ollamaTried = false;

  /// Si Ollama está configurado pero cerrado, lo abre (ollama serve) y espera a que responda (máx. 20 s).
  Future<bool> _startOllama() async {
    final c = cfgs.value.where((x) => x.id == 'ollama' && x.enabled).firstOrNull;
    if (c == null || !Platform.isWindows || !await _configured(c)) return false;
    Future<bool> up() async {
      try {
        final s = await Socket.connect('127.0.0.1', 11434, timeout: const Duration(seconds: 1));
        s.destroy();
        return true;
      } catch (_) {
        return false;
      }
    }

    if (await up()) return false; // ya estaba abierto: no hay nada que arrancar
    try {
      await Process.start('ollama', ['serve'], mode: ProcessStartMode.detached);
    } catch (_) {
      return false;
    }
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (await up()) {
        final s = _s('ollama');
        s.until = null;
        _set(c, 'Disponible', 'Kairo abrió Ollama automáticamente porque las demás IAs fallaron.');
        return true;
      }
    }
    return false;
  }

  /// Elige qué IA probar primero según la tarea (si está activado):
  /// control de pantalla → la que ve imágenes (Gemini); pregunta simple → la más rápida.
  String? routeFor(String text, {bool screen = false}) {
    if (!HostSettings.instance.get<bool>('smartRoute')) return null;
    final ok = [for (final c in cfgs.value) if (c.enabled && _s(c.id).status == 'Disponible') c];
    if (ok.length < 2) return null;
    final t = text.toLowerCase();
    final wantsScreen = screen && RegExp(r'spotify|discord|ventana|pantalla|navegador|chrome|haz clic|pulsa|escribe en|busca en').hasMatch(t);
    if (wantsScreen && ok.any((c) => c.id == 'gemini')) return 'gemini';
    final action = RegExp(r'\b(abre|cierra|pon|sube|baja|crea|borra|mueve|apaga|reinicia|bloquea|copia|lee|busca|cambia|activa|desactiva|recuerda|anota|inicia)\b').hasMatch(t);
    if (action) return null; // el orden del usuario manda
    // Charla normal: se reparte entre las IAs en la nube (la menos usada hoy primero) para que ninguna agote su cupo.
    // Pollinations y la IA local se reservan para cuando las demás no puedan.
    final cloud = [for (final c in ok) if (c.id != 'ollama' && c.id != 'pollinations') c];
    if (cloud.isEmpty) return null;
    cloud.sort((a, b) => _s(a.id).today.compareTo(_s(b.id).today));
    return cloud.first.id;
  }

  /// Una ronda con una IA concreta, sin cambio automático (para comparar respuestas).
  Stream<AiEvent> roundOn(String id, List<NMsg> convo, {String? system}) async* {
    final c = _cfg(id);
    final key = await _st.read(key: 'ai_${id}_key');
    final model = await _st.read(key: 'ai_${id}_model');
    if ((model ?? '').isEmpty) throw AiError(0, 'Sin modelo');
    yield* (await _make(c, key, model!)).round(convo, system: system);
    await _count(c);
  }

  /// Datos para el panel de consumo y analítica.
  Map<String, Object?> analytics() => {
        'providers': [
          for (final c in cfgs.value)
            {
              'id': c.id,
              'name': c.name,
              'enabled': c.enabled,
              'status': _s(c.id).status,
              'tools': _s(c.id).tools,
              'today': _s(c.id).today,
              'month': _s(c.id).month,
              'fails': _s(c.id).fails,
              'avgMs': _s(c.id).avgMs,
              'lastError': _s(c.id).lastError,
              'days': _s(c.id).days,
            }
        ],
      };

  /// Una ronda con cambio automático. Solo se cambia de IA si la anterior falló
  /// antes de emitir nada. `sticky` = proveedor de la ronda anterior (se prueba primero).
  Stream<AiEvent> round(List<NMsg> convo, {String? system, List<Map<String, dynamic>>? tools, String? sticky}) async* {
    final order = [...cfgs.value.where((c) => c.enabled)];
    if (tools != null) {
      final con = [for (final c in order) if (_s(c.id).tools != false) c];
      final sin = [for (final c in order) if (_s(c.id).tools == false) c];
      order
        ..clear()
        ..addAll([...con, ...sin]);
    }
    if (sticky != null) {
      final i = order.indexWhere((c) => c.id == sticky);
      if (i > 0) order.insert(0, order.removeAt(i));
    }
    AiError? last;
    var tried = 0;
    DateTime? soonest;
    for (final c in order) {
      final s = _s(c.id);
      if (s.until != null && DateTime.now().isBefore(s.until!)) {
        if (soonest == null || s.until!.isBefore(soonest)) soonest = s.until;
        continue;
      }
      final key = await _st.read(key: 'ai_${c.id}_key');
      final model = await _st.read(key: 'ai_${c.id}_model');
      final acct = c.needsAccount ? (await _st.read(key: 'ai_${c.id}_acct') ?? '') : 'x';
      if ((model ?? '').isEmpty || (c.needsKey && (key ?? '').isEmpty) || acct.isEmpty) continue;
      final toolsOk = await _st.read(key: 'ai_${c.id}_tools') != 'v2:0';
      final p = await _make(c, key, model!);
      tried++;
      var emitted = false;
      final said = StringBuffer();
      final t0 = DateTime.now();
      try {
        yield AiUsed(c.id, c.name);
        final sys = toolsOk
            ? system
            : '${system ?? ''} AVISO: en esta IA no tienes herramientas. No digas que hiciste acciones en el PC; si el usuario pide una, explica que esta IA no puede y que lo reintente cuando haya una IA con herramientas.';
        await for (final e in p.round(convo, system: sys, tools: toolsOk ? tools : null)) {
          if (!emitted) {
            s.lat.add(DateTime.now().difference(t0).inMilliseconds);
            if (s.lat.length > 20) s.lat.removeAt(0);
          }
          emitted = true;
          if (e is AiText) {
            said.write(e.text);
            // Respuesta sin sentido: se borra lo escrito y contesta la siguiente IA.
            if (garbled(said.toString())) throw AiError(0, '${c.name} dio una respuesta sin sentido');
          }
          yield e;
        }
        await _count(c);
        return;
      } on AiError catch (e) {
        last = e;
        s.fails++;
        s.lastError = e.friendly;
        _fail(c, e);
        if (emitted) yield AiReset();
      } catch (e) {
        s.fails++;
        _failState(c, e);
        s.lastError = s.note;
        last = AiError(0, '${c.name}: ${_s(c.id).status.toLowerCase()}');
        if (emitted) yield AiReset();
      }
    }
    if (!_ollamaTried && HostSettings.instance.get<bool>('ollamaAuto') && await _startOllama()) {
      _ollamaTried = true;
      try {
        yield* round(convo, system: system, tools: tools, sticky: 'ollama');
        return;
      } finally {
        _ollamaTried = false;
      }
    }
    if (last != null) throw last;
    if (tried == 0 && soonest != null) {
      final h = soonest.hour.toString().padLeft(2, '0'), m = soonest.minute.toString().padLeft(2, '0');
      throw AiError(0, 'Todas las IAs están en espera; la primera vuelve a las $h:$m.');
    }
    throw AiError(0, 'No hay ninguna IA configurada: añade una clave y un modelo en el PC.');
  }
}
