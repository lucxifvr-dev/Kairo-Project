part of 'host.dart';

/// Tipos de mensaje añadidos en 1.1 (todos requieren dispositivo autenticado).
const _extTypes = {
  'chat_meta', 'chat_new2', 'note_list', 'note_add', 'note_del', 'task_list', 'task_add', 'task_done', 'task_del', 'recipe_list', 'recipe_save', 'recipe_del', 'recipe_run',
  'settings_get', 'settings_set', 'timer_list', 'timer_cancel', 'sessions', 'sessions_clear', 'daily_get', 'sys_stats', 'net_status', 'now_playing', 'lyrics', 'rules_list', 'rules_save', 'rules_delete', 'log_repeat', 'md_export', 'slide', 'phone_status', 'find_phone', 'images_to_pdf', 'open_received', 'analytics',
  'mem_suggest_list', 'mem_suggest_answer', 'ai_last', 'ai_compare', 'action_run',
  'day_get', 'undo', 'power', 'pc_extra',
  'stats_personal', 'clip_set', 'clip_get', 'clip_history', 'screenshot', 'file_put', 'file_list', 'file_get', 'screen_view', 'input', 'spotify_status', 'spotify_connect', 'spotify_disconnect',
};

int _lastShot = 0;

/// Subidas de archivos en curso (móvil → PC): id → (archivo temporal, siguiente trozo esperado, nombre final).
final _uploads = <String, ({File tmp, int next, String name})>{};

/// Acciones que el móvil puede lanzar directamente (botones del mando), sin pasar por la IA.
/// Solo acciones libres: las de confirmación nunca se ejecutan por esta vía.
const _directActions = {
  'set_volume', 'get_volume', 'media_control', 'get_system_stats', 'get_network_status', 'list_audio_outputs',
  'set_audio_output', 'list_hung_apps', 'set_brightness', 'open_night_light', 'set_power_plan', 'get_weather',
  'open_url', // abrir en la PC un enlace compartido desde el móvil
  'focus_mode', // modo concentración desde el panel
  'list_app_volumes', 'set_app_volume', // mezclador por programa en el panel
  'play_similar', // «algo parecido» desde la tarjeta de música
  'list_microphones', 'set_microphone', 'sleep_timer', 'cancel_shutdown', 'monitor_off', // tarjetas de Controles
  'lock_screen', // bloquear solo protege: se permite desde atajos y mosaicos del móvil
};

extension _HostExt on HostServer {
  Future<void> _ext(WebSocket ws, Envelope m) async {
    final p = m.payload;
    var out = <String, Object?>{};
    final hub = Hub.instance, st = HostSettings.instance;
    try {
      switch (m.type) {
        case 'chat_new2':
          out = {'id': await chats.create(incognito: p['incognito'] == true)};
        case 'chat_meta':
          final id = '${p['chatId']}';
          final ok = await chats.setMeta(id,
              title: p['title'] is String ? p['title'] as String : null,
              pinned: p['pinned'] is bool ? p['pinned'] as bool : null,
              archived: p['archived'] is bool ? p['archived'] as bool : null);
          if (!ok) throw StateError('bad');
        case 'task_list':
          await hub.tasks.load();
          out = {'tasks': hub.tasks.items.value};
        case 'task_add':
          final t = '${p['text'] ?? ''}'.trim();
          if (t.isEmpty || t.length > 300) throw StateError('bad');
          final w = '${p['when'] ?? ''}'.trim();
          final due = parseWhen(w);
          if (w.isNotEmpty && due == null) throw StateError('bad_when');
          await hub.tasks.add({'text': t, 'done': false, if (due != null) 'due': due.millisecondsSinceEpoch});
        case 'task_done':
          await hub.tasks.update('${p['id']}', {'done': p['done'] != false, 'doneTs': DateTime.now().millisecondsSinceEpoch});
        case 'task_del':
          await hub.tasks.remove('${p['id']}');
        case 'note_list':
          await hub.notes.load();
          out = {'notes': hub.notes.items.value};
        case 'note_add':
          final t = '${p['text'] ?? ''}'.trim();
          if (t.isEmpty || t.length > 1000) throw StateError('bad');
          await hub.notes.add({'text': t});
        case 'note_del':
          await hub.notes.remove('${p['id']}');
        case 'recipe_list':
          out = {'recipes': hub.recipes.items.value};
        case 'recipe_save':
          final name = '${p['name'] ?? ''}'.trim();
          final steps = [for (final x in (p['steps'] as List? ?? const [])) '$x'.trim()].where((x) => x.isNotEmpty).toList();
          if (name.isEmpty || name.length > 40 || steps.isEmpty || steps.length > 12 || steps.any((x) => x.length > 500)) throw StateError('bad');
          final id = p['id'];
          if (id is String && await hub.recipes.update(id, {'name': name, 'steps': steps})) break;
          await hub.recipes.add({'name': name, 'steps': steps, 'icon': 'bolt'});
        case 'recipe_del':
          await hub.recipes.remove('${p['id']}');
        case 'recipe_run':
          out = {'text': await _runRecipe('${p['name']}')};
        case 'settings_get':
          out = st.all;
        case 'settings_set':
          final k = '${p['key']}';
          // Los permisos delicados solo se cambian desde la propia PC (no desde el móvil).
          if (const {'remoteInput', 'anydesk'}.contains(k) && !_isLocal(ws)) throw StateError('local_only');
          if (!await st.set(k, p['value'])) throw StateError('bad');
        case 'timer_list':
          out = {'timers': hub.timers.value};
        case 'timer_cancel':
          hub.cancelTimer('${p['id']}');
        case 'sessions':
          await hub.sessions.load();
          out = {'sessions': hub.sessions.items.value.reversed.take(100).toList()};
        case 'sessions_clear':
          // Solo desde la propia PC: un móvil no puede borrar el rastro de sus conexiones.
          if (!_isLocal(ws)) throw StateError('local_only');
          await hub.sessions.clear();
        case 'day_get':
          out = await _dayGet();
        case 'undo':
          // Pulsar «Deshacer» ya es la confirmación.
          out = (await Actions.run('undo_last', {})).toJson();
        case 'power':
          // Botones de Energía: la app ya preguntó (en el móvil, con huella). Nunca lo lanza la IA por aquí.
          final a = '${p['action']}';
          if (p['confirmed'] != true || !const {'shutdown', 'restart', 'sleep'}.contains(a)) throw StateError('not_allowed');
          final r = await Actions.run('power_action', {'action': a});
          await actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': 'power_action', 'args': Actions.describe('power_action', {'action': a}),
            'level': 'confirm', 'decision': 'approved', 'ok': r.ok, 'message': r.label, 'device': _auth[ws]?.name ?? '',
          });
          out = r.toJson();
        case 'pc_extra':
          if (p['night'] is bool) await setNightLight(p['night'] as bool);
          out = await pcExtra();
        case 'daily_get':
          out = await _dailyGet();
        case 'sys_stats':
          // Sondeo del panel: lectura directa de Windows (sin PowerShell). La lista de programas solo bajo petición.
          out = await SysInfo.instance.snapshot();
          if (p['top'] == true) out = (await Actions.run('get_system_stats', {})).toJson();
          out = {...out, 'device': Hardware.kind.name};
        case 'slide' || 'phone_status' || 'find_phone' || 'images_to_pdf' || 'open_received':
          out = await _phoneMsg(ws, m.type, p);
        case 'log_repeat':
          // Repetir una acción del Registro. Solo desde esta PC (pulsar el botón es la confirmación);
          // las acciones bloqueadas nunca se repiten.
          if (!_isLocal(ws)) throw StateError('local_only');
          final ts = (p['ts'] as num?)?.toInt();
          final e = actionLog.last(200).where((x) => x['ts'] == ts).firstOrNull;
          final raw = e?['raw'];
          final name = '${e?['action']}';
          if (e == null || raw is! Map || Actions.riskOf(name) == null) throw StateError('cannot_repeat');
          final args = Map<String, dynamic>.from(raw);
          final r = await Actions.run(name, args);
          await actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': name, 'args': Actions.describe(name, args), 'raw': args,
            'level': Actions.riskOf(name)!.name, 'decision': 'direct', 'ok': r.ok, 'message': r.label, 'device': 'Esta PC',
          });
          out = r.toJson();
        case 'md_export':
          // Exporta un chat a Markdown en Documentos/Kairo/Chats (solo en esta PC).
          final c = await chats.get('${p['chatId']}');
          if (c == null) throw StateError('bad');
          final s = Platform.pathSeparator;
          final dir = Directory('$userHome${s}Documents${s}Kairo${s}Chats')..createSync(recursive: true);
          final title = '${c['title'] ?? 'Chat'}'.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
          final md = StringBuffer('# ${c['title'] ?? 'Chat'}\n\n');
          for (final m in (c['messages'] as List? ?? const [])) {
            final r = '${(m as Map)['role']}';
            final when = m['ts'] is int ? DateTime.fromMillisecondsSinceEpoch(m['ts'] as int).toString().substring(0, 16) : '';
            md.writeln(r == 'user' ? '**Tú** · $when\n' : r == 'action' ? '> ${m['text']}\n' : '**Kairo** · $when\n');
            if (r != 'action') md.writeln('${m['text']}\n');
          }
          final f = File('${dir.path}$s${title.isEmpty ? 'Chat' : (title.length > 60 ? title.substring(0, 60) : title)}.md');
          await f.writeAsString(md.toString());
          out = {'path': f.path};
        case 'rules_list':
          await rules.load();
          out = {'rules': rules.items.value, 'triggers': ruleTriggers, 'thens': ruleThens};
        case 'rules_save':
          await rules.load();
          out = {'rule': await rules.save(Map<String, dynamic>.from(p['rule'] as Map))};
        case 'rules_delete':
          await rules.remove('${p['id']}');
        case 'lyrics':
          final l = await Actions.lyrics('${p['artist'] ?? ''}', '${p['title'] ?? ''}');
          out = {'lyrics': l ?? ''};
        case 'now_playing':
          out = await _nowPlayingAny();
        case 'net_status':
          out = (await Actions.run('get_network_status', {})).toJson();
        case 'analytics':
          out = chain.analytics();
        case 'mem_suggest_list':
          out = {'items': hub.suggestions.items.value};
        case 'mem_suggest_answer':
          final id = '${p['id']}';
          final it = hub.suggestions.items.value.where((x) => x['id'] == id).firstOrNull;
          if (it != null && p['accept'] == true) await memory.add('${it['text']}');
          await hub.suggestions.remove(id);
        case 'ai_last':
          out = {'text': _lastSent['${p['chatId']}'] ?? 'Aún no se ha enviado nada en este chat.'};
        case 'ai_compare':
          out = {'answers': await _compare('${p['text'] ?? ''}')};
        case 'stats_personal':
          out = await _personalStats();
        case 'download_url':
          out = await _download(Map<String, dynamic>.from(p));
        case 'clip_set':
          final t = '${p['text'] ?? ''}';
          if (t.isEmpty || t.length > 5000) throw StateError('bad');
          out = (await Actions.run('set_clipboard', {'text': t})).toJson();
        case 'clip_get':
          // Leer el portapapeles es delicado: solo lo pide el usuario desde su móvil vinculado (con huella/PIN en el móvil).
          final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', 'Get-Clipboard -Raw'], stdoutEncoding: utf8);
          final t = '${r.stdout}'.trimRight();
          out = {'text': t.length > 5000 ? t.substring(0, 5000) : t};
          unawaited(actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': 'clip_get', 'args': 'Portapapeles enviado al móvil',
            'level': 'confirm', 'decision': 'approved', 'ok': true, 'message': 'Portapapeles leído (${t.length} caracteres)', 'device': _auth[ws]?.name ?? '',
          }));
        case 'clip_history':
          // Igual de delicado que leer el portapapeles: el móvil pide huella/PIN antes.
          out = {'items': clipHistory.take(20).toList()};
          unawaited(actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': 'clip_history', 'args': 'Historial del portapapeles enviado al móvil',
            'level': 'confirm', 'decision': 'approved', 'ok': true, 'message': '${clipHistory.length} elementos', 'device': _auth[ws]?.name ?? '',
          }));
        case 'screenshot':
          // Captura completa de la pantalla para el móvil (se apunta en el Registro).
          if (!Platform.isWindows) throw StateError('windows_only');
          final shot = await RemoteInput.instance.screen(width: 1600);
          if (shot == null) throw StateError('capture_failed');
          out = {'image': shot};
          unawaited(actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': 'screenshot', 'args': 'Captura enviada al móvil',
            'level': 'confirm', 'decision': 'approved', 'ok': true, 'message': 'Captura de pantalla enviada', 'device': _auth[ws]?.name ?? '',
          }));
        case 'file_put':
          out = await _filePut(p);
        case 'file_list':
          out = (await Actions.run('list_dir', {'path': '${p['path'] ?? 'downloads'}'})).toJson();
        case 'file_get':
          final path = Actions.resolvePath(p['path']);
          if (path == null || !await File(path).exists()) throw StateError('bad_path');
          final f = File(path);
          final len = await f.length();
          if (len > 100 * 1024 * 1024) throw StateError('too_big');
          final off = (p['offset'] as num?)?.toInt() ?? 0;
          if (off < 0 || off > len) throw StateError('bad');
          final raf = await f.open();
          try {
            await raf.setPosition(off);
            final chunk = await raf.read(256 * 1024);
            out = {'size': len, 'offset': off, 'data': base64Encode(chunk), 'name': path.split(RegExp(r'[\\/]')).last};
          } finally {
            await raf.close();
          }
        case 'screen_view':
          if (!st.get<bool>('remoteInput')) throw StateError('remote_off');
          if (!Platform.isWindows) throw StateError('windows_only');
          final w = ((p['width'] as num?)?.toInt() ?? 960).clamp(320, 1600);
          final img = await RemoteInput.instance.screen(width: w);
          if (img == null) throw StateError('capture_failed');
          // Si la pantalla no cambió, no se reenvía la imagen (ahorra red y batería en el móvil).
          final h = img.hashCode ^ img.length;
          out = h == _lastShot && p['force'] != true ? {'same': true} : {'image': img};
          _lastShot = h;
        case 'input':
          if (!st.get<bool>('remoteInput')) throw StateError('remote_off');
          if (!Platform.isWindows) throw StateError('windows_only');
          final ri = RemoteInput.instance;
          switch ('${p['kind']}') {
            case 'move':
              ri.move((p['dx'] as num?)?.round() ?? 0, (p['dy'] as num?)?.round() ?? 0);
            case 'click':
              ri.click(right: p['right'] == true, double: p['double'] == true);
            case 'scroll':
              ri.scroll((p['dy'] as num?)?.round() ?? 0);
            case 'key':
              if (!ri.key('${p['key']}')) throw StateError('bad_key');
            case 'text':
              await ri.type('${p['text'] ?? ''}');
            default:
              throw StateError('bad');
          }
        case 'spotify_status':
          out = {'connected': await Spotify.instance.connected, 'client': await Spotify.instance.clientId() ?? '', 'redirect': Spotify.redirect};
        case 'spotify_connect':
          if (!_isLocal(ws)) throw StateError('local_only'); // la autorización se abre en el navegador de la PC
          out = {'text': await Spotify.instance.connect('${p['client'] ?? ''}')};
        case 'spotify_disconnect':
          await Spotify.instance.disconnect();
        case 'action_run':
          final n = '${p['name']}';
          if (!_directActions.contains(n)) throw StateError('not_allowed');
          final args = p['args'] is Map ? Map<String, dynamic>.from(p['args'] as Map) : <String, dynamic>{};
          final r = await Actions.run(n, args);
          // Las lecturas automáticas (panel y mando del móvil) no ensucian el Registro: solo lo que cambia algo.
          const reads = {'get_volume', 'list_audio_outputs', 'list_app_volumes', 'get_system_stats', 'get_network_status', 'list_hung_apps', 'get_weather', 'list_microphones'};
          if (!reads.contains(n)) await actionLog.add({
            'ts': DateTime.now().millisecondsSinceEpoch, 'chatId': '', 'action': n, 'args': Actions.describe(n, args),
            'level': 'free', 'decision': 'direct', 'ok': r.ok, 'message': r.label, 'device': _auth[ws]?.name ?? '',
          });
          out = r.toJson();
      }
      _send(ws, Envelope(m.type, replyTo: m.id, payload: out));
    } catch (e) {
      _send(ws, Envelope('error', replyTo: m.id, payload: {'code': e is StateError ? e.message : 'bad_message'}));
    }
  }

  bool _isLocal(WebSocket ws) => _localId.isNotEmpty && _auth[ws]?.id == _localId;

  /// Recibe un archivo del móvil por trozos (máx. 100 MB) y lo guarda en Descargas\Kairo.
  Future<Map<String, Object?>> _filePut(Map<String, Object?> p) async {
    final up = '${p['uploadId']}', idx = (p['idx'] as num?)?.toInt() ?? -1, total = (p['total'] as num?)?.toInt() ?? 0;
    if (!RegExp(r'^[A-Za-z0-9_-]{8,32}$').hasMatch(up) || total < 1 || total > 3200 || idx < 0 || idx >= total) throw StateError('bad');
    final data = base64Decode('${p['data'] ?? ''}');
    if (data.length > 48 * 1024) throw StateError('bad');
    var cur = _uploads[up];
    if (idx == 0) {
      var name = '${p['name'] ?? 'archivo'}'.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
      if (name.isEmpty || name.startsWith('.')) name = 'archivo$name';
      if (name.length > 120) name = name.substring(name.length - 120);
      final s = Platform.pathSeparator;
      final dir = Directory('$userHome${s}Downloads${s}Kairo');
      await dir.create(recursive: true);
      final tmp = File('${dir.path}$s.$up.part');
      await tmp.writeAsBytes(const []);
      if (_uploads.length >= 20) {
        // Subidas que se quedaron a medias: se tira la más antigua.
        final old = _uploads.remove(_uploads.keys.first);
        unawaited(old!.tmp.delete().then((_) {}, onError: (Object _) {}));
      }
      cur = (tmp: tmp, next: 0, name: name);
    }
    if (cur == null || cur.next != idx) throw StateError('out_of_order');
    await cur.tmp.writeAsBytes(data, mode: FileMode.append, flush: idx == total - 1);
    _uploads[up] = (tmp: cur.tmp, next: idx + 1, name: cur.name);
    if (idx < total - 1) return {'next': idx + 1};
    _uploads.remove(up);
    final dir = cur.tmp.parent.path;
    final s = Platform.pathSeparator;
    var dest = '$dir$s${cur.name}';
    final dot = cur.name.lastIndexOf('.');
    for (var i = 1; await File(dest).exists(); i++) {
      dest = dot > 0 ? '$dir$s${cur.name.substring(0, dot)} ($i)${cur.name.substring(dot)}' : '$dir$s${cur.name} ($i)';
    }
    await cur.tmp.rename(dest);
    await markFromWeb(dest);
    _notice('📥 Archivo recibido del móvil: ${dest.split(s).last} (Descargas/Kairo)');
    return {'done': true, 'path': dest};
  }

  /// Estilo de respuesta e instrucciones propias del usuario.
  String _style() {
    final st = HostSettings.instance;
    final tone = switch (st.get<String>('tone')) {
      'amable' => 'Tono cercano y amable.',
      'hacker' => 'Estilo terminal: frases cortas, técnico, puedes usar formato tipo consola (\$ comando).',
      'profesor' => 'Explica el porqué de las cosas con claridad, como un buen profesor.',
      'ensename' => 'MODO ENSÉÑAME: no ejecutes acciones en el PC; explica al usuario paso a paso cómo hacerlo él mismo.',
      _ => 'Respuestas breves y directas.',
    };
    final custom = st.get<String>('custom').trim();
    final en = st.get<String>('lang') == 'en' ? '\nAnswer in English.' : '';
    return '\n\n$tone$en${custom.isEmpty ? '' : '\nInstrucciones del usuario: $custom'}';
  }

  /// Oculta correos, teléfonos, tarjetas e IBAN antes de enviar texto a una IA externa.
  String _redact(String t) => redactSensitive(t);

  List<NMsg> _redactConvo(List<NMsg> c) {
    if (!HostSettings.instance.get<bool>('redact')) return c;
    return [
      for (final x in c)
        x.role == 'user' || x.role == 'tool'
            ? NMsg(x.role, _redact(x.text), calls: x.calls, callId: x.callId, name: x.name, raw: x.raw, rawFrom: x.rawFrom, image: x.image)
            : x
    ];
  }

  /// Ejecuta una receta: un chat nuevo y cada paso como una orden, de uno en uno.
  Future<String> _runRecipe(String name) async {
    final hub = Hub.instance;
    await hub.recipes.load();
    final q = name.trim().toLowerCase();
    final r = hub.recipes.items.value.where((x) => '${x['name']}'.toLowerCase() == q).firstOrNull ??
        hub.recipes.items.value.where((x) => '${x['name']}'.toLowerCase().contains(q)).firstOrNull;
    if (r == null) return 'No existe la receta "$name"';
    final steps = [for (final s in r['steps'] as List) '$s'];
    final cid = await chats.create();
    await chats.setMeta(cid, title: '▶ ${r['name']}');
    _notice('Receta «${r['name']}» en marcha (${steps.length} pasos)');
    unawaited(() async {
      final ws = await _sinkWs();
      for (final s in steps) {
        await _chatSend(ws, Envelope('chat_send', payload: {'chatId': cid, 'text': s}));
        while (_gens.containsKey(cid)) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
      _notice('Receta «${r['name']}» terminada');
    }());
    return 'Receta «${r['name']}» iniciada: ${steps.length} pasos';
  }

  /// La misma pregunta a dos IAs distintas, sin herramientas.
  Future<List<Map<String, String>>> _compare(String text) async {
    if (text.trim().isEmpty || text.length > 4000) throw StateError('bad');
    final ids = [for (final c in chain.cfgs.value) if (c.enabled && (chain.states.value[c.id]?.usable ?? false)) c.id].take(2).toList();
    if (ids.length < 2) throw StateError('need_two');
    final res = await Future.wait([
      for (final id in ids)
        () async {
          final b = StringBuffer();
          try {
            await for (final e in chain.roundOn(id, [NMsg.user(_redact(text))], system: 'Responde en español, breve y claro.')) {
              if (e is AiText) b.write(e.text);
            }
          } catch (e) {
            b.write('(error: ${e is AiError ? e.friendly : e.runtimeType})');
          }
          return {'provider': chain.cfgs.value.firstWhere((c) => c.id == id).name, 'text': b.toString()};
        }(),
    ]);
    return res;
  }

  /// Comandos con barra: se ejecutan al instante, sin gastar IA. Devuelve false si no es un comando.
  Future<bool> _slash(WebSocket ws, Envelope m, String id, String text) async {
    if (!text.startsWith('/')) return false;
    final parts = text.substring(1).trim().split(RegExp(r'\s+'));
    final cmd = parts.first.toLowerCase(), arg = parts.skip(1).join(' ');
    Future<String> act(String n, Map<String, dynamic> a) async {
      final r = await Actions.run(n, a);
      return '${r.ok ? '✓' : '✗'} ${r.label}';
    }

    String out;
    switch (cmd) {
      case 'vol' || 'volumen':
        out = arg.isEmpty ? await act('get_volume', {}) : await act('set_volume', {'percent': int.tryParse(arg.replaceAll('%', '')) ?? -1});
      case 'silencio' || 'mute':
        out = await act('set_volume', {'percent': 0});
      case 'pausa' || 'play':
        out = await act('media_control', {'action': 'play_pause'});
      case 'sig' || 'siguiente':
        out = await act('media_control', {'action': 'next'});
      case 'ant' || 'anterior':
        out = await act('media_control', {'action': 'previous'});
      case 'nota':
        out = await act('add_note', {'text': arg});
      case 'notas':
        await Hub.instance.notes.load();
        final l = Hub.instance.notes.items.value.reversed.take(15).toList();
        out = l.isEmpty ? 'No hay notas' : l.map((n) => '• ${n['text']}').join('\n');
      case 'recordar' || 'recordatorio':
        final mm = RegExp(r'^(\d{1,2}:\d{2}|\d+\s*m(?:in)?)\s+(.+)$').firstMatch(arg);
        if (mm == null) {
          out = '✗ Uso: /recordar 18:30 texto  ·  /recordar 20m texto';
        } else {
          final w = mm.group(1)!;
          out = await act('set_reminder', {'text': mm.group(2), if (w.contains(':')) 'time': w else 'minutes': int.parse(w.replaceAll(RegExp(r'\D'), ''))});
        }
      case 'temporizador' || 'timer':
        out = await act('start_timer', {'minutes': num.tryParse(arg) ?? -1, 'label': 'Temporizador'});
      case 'pomodoro':
        out = await act('start_pomodoro', {});
      case 'clima' || 'tiempo':
        out = await act('get_weather', {if (arg.isNotEmpty) 'city': arg});
      case 'sistema' || 'pc':
        out = await act('get_system_stats', {});
      case 'red':
        out = await act('get_network_status', {});
      case 'audio':
        out = arg.isEmpty ? await act('list_audio_outputs', {}) : await act('set_audio_output', {'name': arg});
      case 'colgadas':
        out = await act('list_hung_apps', {});
      case 'mañana' || 'manana' || 'resumen':
        final d = await _dailyGet();
        final pend = (d['tasks'] as List).where((t) => (t as Map)['done'] != true).length;
        out = '✓ ${['${d['weather']}', '${d['pc']}', '$pend tareas pendientes hoy'].where((x) => x.isNotEmpty).join(' · ')}';
      case 'receta' || 'modo':
        out = await _runRecipe(arg);
      case 'ayuda' || 'help':
        out = 'Comandos: /vol 40 · /silencio · /pausa · /sig · /ant · /nota texto · /notas · /recordar 18:30 texto · '
            '/mañana · /temporizador 10 · /pomodoro · /clima ciudad · /sistema · /red · /audio [nombre] · /colgadas · /receta nombre';
      default:
        out = '✗ Comando desconocido. Escribe /ayuda';
    }
    await chats.append(id, 'user', text);
    await chats.append(id, 'action', out);
    _send(ws, Envelope('chat_action', replyTo: m.id, payload: {'chatId': id, 'text': out, 'ok': !out.startsWith('✗')}));
    _send(ws, Envelope('chat_done', replyTo: m.id, payload: {'chatId': id, 'cancelled': false, 'usage': '', 'provider': 'comando'}));
    return true;
  }

  /// Estadísticas personales: órdenes, racha de días, horas más activas y acciones más usadas.
  Future<Map<String, Object?>> _personalStats() async {
    final days = <String, int>{}, hours = List<int>.filled(24, 0);
    var orders = 0;
    for (final c in await chats.list()) {
      final full = await chats.get('${c['id']}');
      for (final m in (full?['messages'] as List? ?? const [])) {
        if (m['role'] != 'user' || m['ts'] is! int) continue;
        orders++;
        final d = DateTime.fromMillisecondsSinceEpoch(m['ts'] as int);
        hours[d.hour]++;
        final k = d.toIso8601String().substring(0, 10);
        days[k] = (days[k] ?? 0) + 1;
      }
    }
    var streak = 0;
    for (var d = DateTime.now(); days.containsKey(d.toIso8601String().substring(0, 10)); d = d.subtract(const Duration(days: 1))) {
      streak++;
    }
    final acts = <String, int>{};
    var okN = 0, total = 0;
    try {
      final f = File('$kairoDir${Platform.pathSeparator}actions.jsonl');
      final lines = await f.readAsLines();
      for (final l in lines.length > 5000 ? lines.sublist(lines.length - 5000) : lines) {
        try {
          final j = jsonDecode(l) as Map;
          acts['${j['action']}'] = (acts['${j['action']}'] ?? 0) + 1;
          total++;
          if (j['ok'] == true) okN++;
        } catch (_) {}
      }
    } catch (_) {}
    final top = (acts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).map((e) => {'name': e.key, 'n': e.value}).toList();
    var peak = 0;
    for (var h = 1; h < 24; h++) {
      if (hours[h] > hours[peak]) peak = h;
    }
    return {
      'orders': orders, 'activeDays': days.length, 'streak': streak, 'peakHour': orders == 0 ? null : peak,
      'actions': total, 'okRate': total == 0 ? null : (okN * 100 / total).round(), 'top': top, 'hours': hours,
    };
  }

  /// Registro de sesiones y alerta de intentos fallidos.
  void _session(String kind, WebSocket? ws, {String device = '', String code = ''}) {
    unawaited(Hub.instance.sessions.add({'kind': kind, 'device': device, 'code': code}));
    if (kind == 'fail') {
      final cut = DateTime.now().millisecondsSinceEpoch - 600000;
      final n = Hub.instance.sessions.items.value.where((s) => s['kind'] == 'fail' && (s['ts'] as int) > cut).length;
      if (n == 3 || n == 10) _notice('⚠ Seguridad: $n intentos de conexión fallidos en 10 minutos');
    }
  }

  /// Tras una conversación con varios mensajes, propone (no guarda) un dato estable que recordar.
  Future<void> _suggestMemory(String id) async {
    final st = HostSettings.instance, hub = Hub.instance;
    if (!st.get<bool>('memSuggest')) return;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (hub.suggestions.items.value.where((s) => '${s['day']}' == today).length >= 3) return;
    final c = await chats.get(id);
    if (c == null || c['incognito'] == true) return;
    final users = [for (final x in c['messages'] as List) if (x['role'] == 'user') '${x['text']}'];
    // Cuesta una petición a la IA: solo una vez por chat (al sexto mensaje) y una al día. Antes era tras CADA mensaje.
    if (users.length != 6 || st.get<String>('memAskDay') == today) return;
    await st.set('memAskDay', today);
    final known = memory.facts.map((f) => '- ${f['text']}').join('\n');
    final b = StringBuffer();
    await for (final e in chain.round([
      NMsg.user('Mensajes del usuario:\n${_redact(users.take(20).join('\n'))}\n\nYa recordado:\n${known.isEmpty ? '(nada)' : known}\n\n'
          'Si hay UN dato personal estable y útil de recordar (preferencia, nombre, carpeta habitual…) que no esté ya, escríbelo en una frase corta. Si no, responde exactamente NADA.')
    ], system: 'Extraes recuerdos útiles. Nunca propongas contraseñas, claves ni datos bancarios.')) {
      if (e is AiReset) b.clear();
      if (e is AiText) b.write(e.text);
    }
    final t = b.toString().trim();
    if (t.isEmpty || t.toUpperCase().startsWith('NADA') || t.length > 200) return;
    await hub.suggestions.add({'text': t, 'day': today, 'chatId': id});
    _notice('💡 Kairo sugiere recordar: «$t» (acéptalo en Ajustes › Memoria)');
  }
}


/// Lo que suena ahora en Spotify, leído del título de su ventana («Artista - Canción»). Gratis y sin la API
/// (funciona con cuenta Free). Si Spotify está en pausa el título es solo «Spotify …».
Future<Map<String, Object?>> _nowPlaying() async {
  if (!Platform.isWindows) return {'running': false};
  try {
    final r = await Process.run('powershell', [
      '-NoProfile', '-NonInteractive', '-Command',
      r"[Console]::OutputEncoding=[Text.Encoding]::UTF8; (Get-Process Spotify -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle } | Select-Object -First 1).MainWindowTitle",
    ], stdoutEncoding: utf8).timeout(const Duration(seconds: 8));
    final t = '${r.stdout}'.trim();
    if (t.isEmpty) {
      final any = await Process.run('tasklist', ['/FI', 'IMAGENAME eq Spotify.exe', '/NH']);
      return {'running': '${any.stdout}'.toLowerCase().contains('spotify.exe'), 'playing': false};
    }
    final i = t.indexOf(' - ');
    if (t.toLowerCase().startsWith('spotify') || i < 0) return {'running': true, 'playing': false};
    final artist = t.substring(0, i).trim(), title = t.substring(i + 3).trim();
    return {'running': true, 'playing': true, 'artist': artist, 'title': title};
  } catch (_) {
    return {'running': false};
  }
}

final _covers = <String, String>{};

/// Portada de la canción con la búsqueda pública de Deezer (gratis, sin clave); si falla, iTunes.
/// Solo se envía «artista canción», una vez por canción (se guarda en memoria). Sin resultado, no hay portada.
Future<String> _cover(String artist, String title) async {
  final key = '$artist|$title';
  final hit = _covers[key];
  if (hit != null) return hit;
  // «Canción (feat. X)» o «Canción - Remastered» buscan peor: se quita lo que va entre paréntesis o tras « - ».
  final clean = title.replaceAll(RegExp(r'\s*[(\[].*?[)\]]'), '').split(' - ').first.trim();
  Future<String> get(Uri u, String Function(Map j) pick) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final r = await (await c.getUrl(u)).close().timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return '';
      return pick(jsonDecode(await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 8))) as Map);
    } catch (_) {
      return '';
    } finally {
      c.close();
    }
  }

  var url = await get(Uri.https('api.deezer.com', '/search', {'q': '$artist $clean', 'limit': '1'}), (j) {
    final d = j['data'] as List? ?? const [];
    return d.isEmpty ? '' : '${((d.first as Map)['album'] as Map?)?['cover_medium'] ?? ''}';
  });
  if (url.isEmpty) {
    url = await get(Uri.https('itunes.apple.com', '/search', {'term': '$artist $clean', 'entity': 'song', 'limit': '1'}), (j) {
      final d = j['results'] as List? ?? const [];
      return d.isEmpty ? '' : '${(d.first as Map)['artworkUrl100'] ?? ''}'.replaceAll('100x100bb', '200x200bb');
    });
  }
  if (_covers.length > 200) _covers.clear();
  _covers[key] = url;
  return url;
}
