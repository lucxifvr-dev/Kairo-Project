part of 'actions.dart';

// ───────────── Música: lo que suena, letra y «algo parecido» (1.2) ─────────────
// Todo con servicios gratuitos y sin clave: LRCLIB (letras) y Deezer (artistas parecidos).
// Lo que suena lo da el anfitrión (controles multimedia de Windows) a través de Actions.nowPlaying.

final _musicActs = <_Act>[
  _Act('get_now_playing', 'Qué suena ahora en la PC (canción, artista, app y si está en pausa).', (a) async {
    final m = await (Actions.nowPlaying?.call() ?? Future.value(<String, Object?>{}));
    if (m['running'] != true || '${m['title'] ?? ''}'.isEmpty) return ActionResult(true, 'No suena nada ahora', {'playing': false});
    return ActionResult(true, '${m['playing'] == true ? 'Suena' : 'En pausa'}: ${m['title']} — ${m['artist']} (${m['app']})',
        {'title': m['title'], 'artist': m['artist'], 'app': m['app'], 'playing': m['playing']});
  }),
  _Act('get_lyrics', 'Letra de una canción (LRCLIB, gratis). Sin parámetros usa la que suena ahora.', (a) async {
    var (t, ar) = ('${a['title'] ?? ''}'.trim(), '${a['artist'] ?? ''}'.trim());
    if (t.isEmpty) {
      final m = await (Actions.nowPlaying?.call() ?? Future.value(<String, Object?>{}));
      (t, ar) = ('${m['title'] ?? ''}', '${m['artist'] ?? ''}');
    }
    if (t.isEmpty) return ActionResult(false, 'No sé qué canción buscar: no suena nada');
    final l = await Actions.lyrics(ar, t);
    if (l == null) return ActionResult(false, 'No encontré la letra de «$t»');
    // A la IA le basta un trozo; la letra entera se ve en la tarjeta de música.
    return ActionResult(true, 'Letra de «$t» — $ar', {'lyrics': l.length > 1500 ? '${l.substring(0, 1500)}…' : l});
  }, props: {'title': {'type': 'string'}, 'artist': {'type': 'string'}}),
  _Act('sleep_timer', 'Temporizador de sueño: dentro de X minutos pausa la música y, si se pide, suspende la PC. minutes=0 lo cancela.', _sleepTimer,
      props: {
        'minutes': {'type': 'integer', 'description': 'Minutos (1-240); 0 cancela el temporizador'},
        'suspend': {'type': 'boolean', 'description': 'Suspender la PC al terminar (por defecto sí)'},
      },
      required: ['minutes'],
      risk: Risk.confirm,
      describe: (a) => (_int(a['minutes']) ?? 0) <= 0
          ? 'Cancelar el temporizador de sueño'
          : 'En ${_int(a['minutes'])} min: pausar la música${a['suspend'] == false ? '' : ' y suspender la PC'}'),
  _Act('presentation_mode', 'Modo presentación: oculta los avisos de Kairo en la pantalla de la PC (siguen llegando al móvil). Se activa solo con presentaciones o pantalla completa.',
      (a) async {
    Actions.presentManual.value = a['on'] != false;
    return ActionResult(true, Actions.presentManual.value ? 'Modo presentación activado: no saldrán avisos en la pantalla de la PC' : 'Modo presentación desactivado');
  }, props: {'on': {'type': 'boolean', 'description': 'true para activarlo, false para quitarlo'}}),
  _Act('pc_usage_report', 'Informe de uso del PC: horas de pantalla por día y programas más usados (calculado en la PC, sin IA).', (a) async {
    final r = await usageReport((_int(a['days']) ?? 7).clamp(1, 35));
    return ActionResult(true, r.$1, r.$2);
  }, props: {'days': {'type': 'integer', 'description': 'Días hacia atrás (1-35, por defecto 7)'}}),
  _Act('play_similar', 'Pone en Spotify una canción parecida (artista relacionado, vía Deezer). Sin parámetros usa la que suena ahora.', _similar,
      props: {'title': {'type': 'string'}, 'artist': {'type': 'string'}}),
];

Future<Object?> _getJsonX(Uri u) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  c.userAgent = 'Kairo (https://github.com/lucxifvr-dev/Kairo-Project)';
  try {
    final r = await (await c.getUrl(u)).close().timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    return jsonDecode(await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 10)));
  } catch (_) {
    return null;
  } finally {
    c.close();
  }
}

String _cleanTitle(String t) => t.replaceAll(RegExp(r'\s*[(\[].*?[)\]]'), '').split(' - ').first.trim();

Future<ActionResult> _similar(Map<String, dynamic> a) async {
  var (t, ar) = ('${a['title'] ?? ''}'.trim(), '${a['artist'] ?? ''}'.trim());
  if (t.isEmpty && ar.isEmpty) {
    final m = await (Actions.nowPlaying?.call() ?? Future.value(<String, Object?>{}));
    (t, ar) = ('${m['title'] ?? ''}', '${m['artist'] ?? ''}');
  }
  if (t.isEmpty && ar.isEmpty) return ActionResult(false, 'No suena nada: dime una canción o artista');
  final s = await _getJsonX(Uri.https('api.deezer.com', '/search', {'q': '$ar ${_cleanTitle(t)}'.trim(), 'limit': '1'}));
  final hit = ((s as Map?)?['data'] as List?)?.firstOrNull as Map?;
  final artistId = (hit?['artist'] as Map?)?['id'];
  if (artistId == null) return ActionResult(false, 'No encontré «$t» para buscar algo parecido');
  final rel = await _getJsonX(Uri.https('api.deezer.com', '/artist/$artistId/related', {'limit': '8'}));
  final arts = (((rel as Map?)?['data'] as List?) ?? const []).cast<Map>();
  if (arts.isEmpty) return ActionResult(false, 'No encontré artistas parecidos');
  final pick = arts[DateTime.now().millisecondsSinceEpoch % (arts.length > 5 ? 5 : arts.length)];
  final top = await _getJsonX(Uri.https('api.deezer.com', '/artist/${pick['id']}/top', {'limit': '5'}));
  final tracks = (((top as Map?)?['data'] as List?) ?? const []).cast<Map>();
  if (tracks.isEmpty) return ActionResult(false, 'No encontré canciones de ${pick['name']}');
  final tr = tracks[DateTime.now().second % tracks.length];
  final q = '${tr['title']} ${pick['name']}';
  // Con Spotify conectado se reproduce directamente; si no, se abre la búsqueda en la app de Spotify.
  if (await Spotify.instance.connected) {
    final r = await _spPlay({'query': q, 'type': 'track'});
    return ActionResult(r.ok, '${r.label} (parecido a ${ar.isEmpty ? t : ar})');
  }
  final uri = 'spotify:search:${Uri.encodeComponent(q)}';
  if (Platform.isWindows) {
    await Process.run('explorer.exe', [uri]);
  } else {
    await _openWith(uri);
  }
  return ActionResult(true, 'Abrí en Spotify «${tr['title']}» de ${pick['name']} (parecido a ${ar.isEmpty ? t : ar}). Pulsa reproducir.');
}

Timer? _sleepT;
DateTime? _sleepAt;

/// Cuándo termina el temporizador de sueño (null si no hay ninguno).
DateTime? get sleepTimerEnd => _sleepAt;

Future<ActionResult> _sleepTimer(Map<String, dynamic> a) async {
  final m = _int(a['minutes']) ?? -1;
  if (m == 0) {
    final had = _sleepT != null;
    _sleepT?.cancel();
    _sleepT = null;
    _sleepAt = null;
    return ActionResult(true, had ? 'Temporizador de sueño cancelado' : 'No había temporizador de sueño');
  }
  if (m < 1 || m > 240) return ActionResult(false, 'Minutos no válidos (1-240)');
  final suspend = a['suspend'] != false;
  _sleepT?.cancel();
  _sleepAt = DateTime.now().add(Duration(minutes: m));
  _sleepT = Timer(Duration(minutes: m), () async {
    _sleepT = null;
    _sleepAt = null;
    try {
      final now = await (Actions.nowPlaying?.call() ?? Future.value(<String, Object?>{}));
      if (now['playing'] == true) await _media({'action': 'play_pause'});
    } catch (_) {}
    if (suspend) {
      await Future<void>.delayed(const Duration(seconds: 5));
      await _power({'action': 'sleep'});
    }
  });
  final at = _sleepAt!;
  return ActionResult(true,
      'A las ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')} pausaré la música${suspend ? ' y suspenderé la PC' : ''}. Para cancelarlo: «cancela el temporizador de sueño».');
}


String _appLabel(String a) => switch (a.toLowerCase()) {
      'chrome' => 'Chrome', 'msedge' => 'Edge', 'brave' => 'Brave', 'thorium' => 'Thorium', 'firefox' => 'Firefox',
      'code' => 'VS Code', 'explorer' => 'Explorador', 'kairo' => 'Kairo', 'discord' => 'Discord', 'spotify' => 'Spotify',
      'windowsterminal' => 'Terminal', 'claude' => 'Claude', 'applicationframehost' => 'Apps de Windows', 'steam' => 'Steam', _ => a,
    };

String _hm(num min) => min >= 60 ? '${(min / 60).floor()} h ${(min % 60).round()} min' : '${min.round()} min';

/// (resumen, datos) del uso del PC en los últimos [days] días (usage.json, lo apunta el anfitrión cada minuto).
Future<(String, Map<String, Object?>)> usageReport(int days) async {
  final f = File('$kairoDataDir${_sep}usage.json');
  if (!await f.exists()) return ('Aún no hay datos de uso (se apuntan mientras Kairo está abierto)', <String, Object?>{});
  final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
  final now = DateTime.now();
  var total = 0.0;
  final apps = <String, double>{};
  final perDay = <String, String>{};
  for (var i = 0; i < days; i++) {
    final d = now.subtract(Duration(days: i));
    final k = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final e = j[k] as Map?;
    if (e == null) continue;
    final t = ((e['total'] as num?) ?? 0).toDouble();
    total += t;
    perDay[k] = _hm(t);
    for (final x in ((e['apps'] as Map?) ?? const {}).entries) {
      final n = _appLabel('${x.key}');
      apps[n] = (apps[n] ?? 0) + (x.value as num).toDouble();
    }
  }
  final projects = <String, double>{};
  for (var i = 0; i < days; i++) {
    final d = now.subtract(Duration(days: i));
    final e = j['${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}'] as Map?;
    for (final x in ((e?['projects'] as Map?) ?? const {}).entries) {
      projects['${x.key}'] = (projects['${x.key}'] ?? 0) + (x.value as num).toDouble();
    }
  }
  final topP = (projects.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).toList();
  final top = (apps.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).toList();
  final activeDays = perDay.length;
  final text = total == 0
      ? 'Sin uso registrado en los últimos $days días'
      : 'Pantalla: ${_hm(total)} en $activeDays día${activeDays == 1 ? '' : 's'} (media ${_hm(total / (activeDays == 0 ? 1 : activeDays))}/día). '
          'Lo más usado: ${top.map((e) => '${e.key} ${_hm(e.value)}').join(', ')}'
          '${topP.isEmpty ? '' : '. Proyectos: ${topP.map((e) => '${e.key} ${_hm(e.value)}').join(', ')}'}';
  return (text, <String, Object?>{'total': _hm(total), 'per_day': perDay, 'top_apps': {for (final e in top) e.key: _hm(e.value)}, 'projects': {for (final e in topP) e.key: _hm(e.value)}});
}
