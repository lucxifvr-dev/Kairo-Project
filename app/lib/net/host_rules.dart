part of 'host.dart';

// ───────────── Reglas «si pasa X, haz Y» (1.2, tanda 2) ─────────────
// Se guardan en rules.json. Un único temporizador de 10 s comprueba los disparadores (sin procesos pesados:
// la lista de programas se lee con tasklist cada 15 s solo si hay reglas de «se abre una app»).
// Cada regla se dispara como mucho una vez por minuto.

const ruleTriggers = {
  'app_open': 'Se abre una app',
  'unlock': 'Desbloqueo la PC',
  'net_back': 'Vuelve internet',
  'new_file': 'Llega un archivo nuevo',
  'cpu_calm': 'Termina un trabajo pesado (la CPU se calma)',
  'idle': 'Llevo un rato sin usar la PC',
  'phone_on': 'Se conecta mi móvil',
};
const ruleThens = {'notify': 'Avisarme', 'recipe': 'Ejecutar una receta', 'order': 'Pedírselo a la IA'};

class RulesStore {
  final items = ValueNotifier<List<Map<String, dynamic>>>([]);
  File get _f => File('$kairoDir${Platform.pathSeparator}rules.json');
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      if (await _f.exists()) items.value = [for (final e in jsonDecode(await _f.readAsString()) as List) Map<String, dynamic>.from(e as Map)];
    } catch (_) {}
  }

  Future<void> _save() async {
    await _f.parent.create(recursive: true);
    await _f.writeAsString(jsonEncode(items.value));
  }

  /// Valida y guarda (crea o reemplaza por id). Devuelve la regla guardada.
  Future<Map<String, dynamic>> save(Map<String, dynamic> r) async {
    final trig = '${r['trigger']}', then = '${r['then']}';
    final arg = '${r['arg'] ?? ''}'.trim(), value = '${r['value'] ?? ''}'.trim();
    if (!ruleTriggers.containsKey(trig) || !ruleThens.containsKey(then)) throw StateError('bad_rule');
    if (value.isEmpty || value.length > 500 || arg.length > 100) throw StateError('bad_rule');
    if (trig == 'app_open' && arg.isEmpty) throw StateError('bad_rule');
    if (trig == 'idle' && (int.tryParse(arg) ?? 0) < 1) throw StateError('bad_rule');
    if (trig == 'new_file' && !const {'downloads', 'documents', 'desktop'}.contains(arg.split(':').first)) throw StateError('bad_rule');
    final id = '${r['id'] ?? ''}'.isEmpty ? DateTime.now().microsecondsSinceEpoch.toRadixString(36) : '${r['id']}';
    final rule = <String, dynamic>{
      'id': id, 'name': '${r['name'] ?? ''}'.trim().isEmpty ? '${ruleTriggers[trig]} → ${ruleThens[then]}' : '${r['name']}'.trim(),
      'enabled': r['enabled'] != false, 'trigger': trig, 'arg': arg, 'then': then, 'value': value,
    };
    final l = [...items.value.where((x) => x['id'] != id), rule];
    if (l.length > 50) throw StateError('too_many');
    items.value = l;
    await _save();
    return rule;
  }

  Future<void> remove(String id) async {
    items.value = [...items.value.where((x) => x['id'] != id)];
    await _save();
  }
}

final rules = RulesStore();

class _RuleState {
  Set<String>? procs;
  int procTick = 0;
  bool? locked;
  final files = <String, Set<String>>{};
  final pending = <String, (int, int)>{}; // archivo → (tamaño, veces visto igual)
  int cpuHot = 0;
  bool idleFired = false;
  final last = <String, int>{};
}

extension _Rules on HostServer {
  void _startRules() {
    unawaited(rules.load());
    final st = _RuleState();
    Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_ruleTick(st).catchError((Object _) {})));
  }

  Iterable<Map<String, dynamic>> _active(String trig) => rules.items.value.where((r) => r['enabled'] == true && r['trigger'] == trig);

  /// Dispara las reglas de [trig] cuyo argumento encaja con [match] (o todas si match es null).
  Future<void> _fireRules(String trig, {String? match, Map<String, String> vars = const {}, _RuleState? st}) async {
    for (final r in _active(trig).toList()) {
      final arg = '${r['arg']}'.toLowerCase();
      // app_open: el nombre del programa contiene el texto. new_file: «carpeta» o «carpeta:filtro» (p. ej. downloads:.pdf).
      final need = switch (trig) {
        'app_open' => arg,
        'new_file' => arg.contains(':') ? arg.split(':').last : '',
        _ => '',
      };
      if (match != null && need.isNotEmpty && !match.toLowerCase().contains(need)) continue;
      final now = DateTime.now().millisecondsSinceEpoch;
      final key = '${r['id']}';
      if (now - (_ruleLast[key] ?? 0) < 60000) continue;
      _ruleLast[key] = now;
      var value = '${r['value']}';
      vars.forEach((k, v) => value = value.replaceAll('{$k}', v));
      _log('Regla «${r['name']}»');
      switch ('${r['then']}') {
        case 'notify':
          _notice('⚡ $value');
        case 'recipe':
          final t = await _runRecipe(value);
          _notice('⚡ ${r['name']}: $t');
        case 'order':
          final cid = await chats.create();
          final ws = await _sinkWs();
          _notice('⚡ ${r['name']}: «$value»');
          unawaited(_chatSend(ws, Envelope('chat_send', payload: {'chatId': cid, 'text': value})));
      }
    }
  }

  Future<void> _ruleTick(_RuleState st) async {
    if (rules.items.value.every((r) => r['enabled'] != true)) return;

    // Desbloqueo
    if (_active('unlock').isNotEmpty) {
      final l = _pcLocked();
      if (l != null) {
        if (st.locked == true && !l) await _fireRules('unlock');
        st.locked = l;
      }
    }

    // Se abre una app (cada 15 s)
    if (_active('app_open').isNotEmpty && Platform.isWindows && ++st.procTick % 2 == 0) {
      final r = await Process.run('tasklist', ['/fo', 'csv', '/nh']);
      final now = {for (final m in RegExp(r'^"([^"]+)"', multiLine: true).allMatches('${r.stdout}')) m[1]!.toLowerCase().replaceAll('.exe', '')};
      final prev = st.procs;
      st.procs = now;
      if (prev != null) {
        for (final p in now.difference(prev)) {
          await _fireRules('app_open', match: p, vars: {'app': p});
        }
      }
    }

    // Archivo nuevo (solo la carpeta, sin subcarpetas; espera a que deje de crecer)
    for (final r in _active('new_file').toList()) {
      final alias = '${r['arg']}'.split(':').first;
      final dir = Actions.resolvePath(alias);
      if (dir == null) continue;
      final names = <String>{};
      try {
        for (final e in Directory(dir).listSync(followLinks: false)) {
          if (e is File) names.add(e.path);
        }
      } catch (_) {
        continue;
      }
      final prev = st.files[alias];
      st.files[alias] = names;
      if (prev == null) continue;
      for (final p in names.difference(prev)) {
        st.pending[p] = (-1, 0);
      }
    }
    for (final p in st.pending.keys.toList()) {
      final f = File(p);
      final low = p.toLowerCase();
      if (!f.existsSync() || low.endsWith('.crdownload') || low.endsWith('.part') || low.endsWith('.tmp') || low.endsWith('.opdownload')) {
        st.pending.remove(p);
        continue;
      }
      final size = f.lengthSync();
      final (s0, n) = st.pending[p]!;
      if (size == s0 && n >= 1) {
        st.pending.remove(p);
        final name = p.split(RegExp(r'[\\/]')).last;
        await _fireRules('new_file', match: name, vars: {'file': name});
      } else {
        st.pending[p] = (size, size == s0 ? n + 1 : 0);
      }
    }

    // La CPU se calma tras 3 min ocupada (render, compilación, exportación…)
    if (_active('cpu_calm').isNotEmpty) {
      try {
        final c = await SysInfo.instance.cpu();
        if (c >= 70) {
          st.cpuHot++;
        } else if (c < 20 && st.cpuHot >= 18) {
          st.cpuHot = 0;
          await _fireRules('cpu_calm');
        } else if (c < 40) {
          st.cpuHot = 0;
        }
      } catch (_) {}
    }

    // Inactividad
    if (_active('idle').isNotEmpty) {
      final idle = _idleMinutes();
      for (final r in _active('idle').toList()) {
        if (idle >= (int.tryParse('${r['arg']}') ?? 9999) && !st.idleFired) {
          st.idleFired = true;
          await _fireRules('idle');
        }
      }
      if (idle < 1) st.idleFired = false;
    }
  }
}

final _ruleLast = <String, int>{};
