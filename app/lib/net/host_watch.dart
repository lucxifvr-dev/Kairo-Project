part of 'host.dart';

// ───────────── Vigilancia ligera de la PC (1.2) ─────────────
// Un temporizador por minuto, sin procesos externos en Windows (todo por FFI):
//  · aviso al móvil cuando alguien desbloquea la PC o inicia sesión,
//  · avisos de salud (disco casi lleno, batería baja, CPU al máximo mucho rato),
//  · resumen semanal sin gastar tokens,
//  · descargas pedidas desde el móvil («Descargar en la PC»).

final _u32 = Platform.isWindows ? ffi.DynamicLibrary.open('user32.dll') : null;
final _k32 = Platform.isWindows ? ffi.DynamicLibrary.open('kernel32.dll') : null;
final _openDesk = _u32?.lookupFunction<ffi.IntPtr Function(ffi.Uint32, ffi.Int32, ffi.Uint32), int Function(int, int, int)>('OpenInputDesktop');
final _closeDesk = _u32?.lookupFunction<ffi.Int32 Function(ffi.IntPtr), int Function(int)>('CloseDesktop');
final _powerStatus = _k32?.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Uint8>), int Function(ffi.Pointer<ffi.Uint8>)>('GetSystemPowerStatus');
final _diskFree = _k32?.lookupFunction<ffi.Int32 Function(ffi.Pointer<pffi.Utf16>, ffi.Pointer<ffi.Uint64>, ffi.Pointer<ffi.Uint64>, ffi.Pointer<ffi.Uint64>),
    int Function(ffi.Pointer<pffi.Utf16>, ffi.Pointer<ffi.Uint64>, ffi.Pointer<ffi.Uint64>, ffi.Pointer<ffi.Uint64>)>('GetDiskFreeSpaceExW');

final _sh32 = Platform.isWindows ? ffi.DynamicLibrary.open('shell32.dll') : null;
final _qns = _sh32?.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Int32>), int Function(ffi.Pointer<ffi.Int32>)>('SHQueryUserNotificationState');

/// true si Windows está en modo presentación o hay una app a pantalla completa (Direct3D o «ocupado»).
bool _presentingNow() {
  final q = _qns;
  if (q == null) return false;
  final p = pffi.calloc<ffi.Int32>();
  try {
    if (q(p) != 0) return false;
    return p.value == 2 /* QUNS_BUSY */ || p.value == 3 /* D3D pantalla completa */ || p.value == 4 /* presentación */;
  } finally {
    pffi.calloc.free(p);
  }
}

final _fgWin = _u32?.lookupFunction<ffi.IntPtr Function(), int Function()>('GetForegroundWindow');
final _winPid = _u32?.lookupFunction<ffi.Uint32 Function(ffi.IntPtr, ffi.Pointer<ffi.Uint32>), int Function(int, ffi.Pointer<ffi.Uint32>)>('GetWindowThreadProcessId');
final _openProc = _k32?.lookupFunction<ffi.IntPtr Function(ffi.Uint32, ffi.Int32, ffi.Uint32), int Function(int, int, int)>('OpenProcess');
final _closeH = _k32?.lookupFunction<ffi.Int32 Function(ffi.IntPtr), int Function(int)>('CloseHandle');
final _procName = _k32?.lookupFunction<ffi.Int32 Function(ffi.IntPtr, ffi.Uint32, ffi.Pointer<pffi.Utf16>, ffi.Pointer<ffi.Uint32>),
    int Function(int, int, ffi.Pointer<pffi.Utf16>, ffi.Pointer<ffi.Uint32>)>('QueryFullProcessImageNameW');

final _winText = _u32?.lookupFunction<ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<pffi.Utf16>, ffi.Int32), int Function(int, ffi.Pointer<pffi.Utf16>, int)>('GetWindowTextW');
final _showWin = _u32?.lookupFunction<ffi.Int32 Function(ffi.IntPtr, ffi.Int32), int Function(int, int)>('ShowWindow');

/// (ventana, título) de la ventana en primer plano.
(int, String)? _foregroundTitle() {
  final fg = _fgWin, gt = _winText;
  if (fg == null || gt == null) return null;
  final h = fg();
  if (h == 0) return null;
  final b = pffi.calloc<ffi.Uint16>(512).cast<pffi.Utf16>();
  try {
    final n = gt(h, b, 512);
    return (h, n <= 0 ? '' : b.toDartString(length: n));
  } finally {
    pffi.calloc.free(b);
  }
}

/// Programa de la ventana en primer plano («chrome», «Code»…), sin procesos externos. null si no se sabe.
String? _foregroundApp() {
  final fg = _fgWin, wp = _winPid, op = _openProc, pn = _procName;
  if (fg == null || wp == null || op == null || pn == null) return null;
  final h = fg();
  if (h == 0) return null;
  final pid = pffi.calloc<ffi.Uint32>();
  final buf = pffi.calloc<ffi.Uint16>(520).cast<pffi.Utf16>();
  final len = pffi.calloc<ffi.Uint32>()..value = 520;
  try {
    wp(h, pid);
    final ph = op(0x1000 /* PROCESS_QUERY_LIMITED_INFORMATION */, 0, pid.value);
    if (ph == 0) return null;
    try {
      if (pn(ph, 0, buf, len) == 0) return null;
      final full = buf.toDartString(length: len.value);
      return full.split(r'\').last.replaceAll(RegExp(r'\.exe$', caseSensitive: false), '');
    } finally {
      _closeH!(ph);
    }
  } finally {
    pffi.calloc.free(pid);
    pffi.calloc.free(buf);
    pffi.calloc.free(len);
  }
}

/// Proyecto según el título de la ventana: «archivo - Proyecto - Visual Studio Code», «Proyecto – archivo» (JetBrains,
/// Android Studio) o «Proyecto - Microsoft Visual Studio». null si no es un editor de código.
String? projectFromTitle(String t) {
  final parts = t.split(RegExp(r' [-–—] ')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
  if (parts.length < 2) return null;
  final last = parts.last.toLowerCase();
  String? p;
  if (last.contains('visual studio code')) {
    p = parts.length >= 3 ? parts[parts.length - 2] : parts.first;
  } else if (last.contains('microsoft visual studio')) {
    p = parts.first;
  } else if (RegExp(r'android studio|intellij|pycharm|webstorm|rider|clion|goland|phpstorm').hasMatch(t.toLowerCase())) {
    p = parts.first;
  }
  if (p == null) return null;
  p = p.replaceAll(RegExp(r'\s*\[.*?\]'), '').replaceAll('●', '').trim();
  return p.isEmpty || p.length > 60 ? null : p;
}

/// Uso del PC por día: minutos con la sesión desbloqueada y minutos por programa (últimos 35 días, solo en esta PC).
Future<void> _countUsage() async {
  final app = _foregroundApp();
  final f = File('$kairoDir${Platform.pathSeparator}usage.json');
  Map<String, dynamic> j = {};
  try {
    if (await f.exists()) j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
  } catch (_) {}
  final n = DateTime.now();
  final day = '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  final d = Map<String, dynamic>.from((j[day] as Map?) ?? {'total': 0, 'apps': {}});
  d['total'] = ((d['total'] as num?) ?? 0) + 1;
  if (app != null && app.isNotEmpty && app.toLowerCase() != 'lockapp') {
    final apps = Map<String, dynamic>.from((d['apps'] as Map?) ?? {});
    apps[app] = ((apps[app] as num?) ?? 0) + 1;
    d['apps'] = apps;
  }
  // Horas por proyecto: el nombre sale del título de los editores de código.
  final proj = projectFromTitle(_foregroundTitle()?.$2 ?? '');
  if (proj != null) {
    final ps = Map<String, dynamic>.from((d['projects'] as Map?) ?? {});
    ps[proj] = ((ps[proj] as num?) ?? 0) + 1;
    d['projects'] = ps;
  }
  j[day] = d;
  final keys = j.keys.toList()..sort();
  while (keys.length > 35) {
    j.remove(keys.removeAt(0));
  }
  try {
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(j));
  } catch (_) {}
}

final _idleInfo = _u32?.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Uint32>), int Function(ffi.Pointer<ffi.Uint32>)>('GetLastInputInfo');
final _tick32 = _k32?.lookupFunction<ffi.Uint32 Function(), int Function()>('GetTickCount');

/// Minutos sin tocar teclado ni ratón (0 si no se sabe).
int _idleMinutes() {
  final f = _idleInfo, t = _tick32;
  if (f == null || t == null) return 0;
  final p = pffi.calloc<ffi.Uint32>(2);
  try {
    p[0] = 8; // cbSize de LASTINPUTINFO
    if (f(p) == 0) return 0;
    return ((t() - p[1]) & 0xFFFFFFFF) ~/ 60000;
  } finally {
    pffi.calloc.free(p);
  }
}

Future<bool> _online() async {
  for (final h in ['1.1.1.1', '8.8.8.8']) {
    try {
      final s = await Socket.connect(h, 53, timeout: const Duration(seconds: 3));
      s.destroy();
      return true;
    } catch (_) {}
  }
  return false;
}

/// true si la PC está bloqueada (la pantalla de bloqueo no deja abrir el escritorio de entrada).
bool? _pcLocked() {
  final open = _openDesk;
  if (open == null) return null;
  final h = open(0, 0, 0x0100 /* DESKTOP_SWITCHDESKTOP */);
  if (h == 0) return true;
  _closeDesk!(h);
  return false;
}

/// (porcentaje, enchufado) o null si no hay batería.
(int, bool)? _battery() {
  final ps = _powerStatus;
  if (ps != null) {
    final p = pffi.calloc<ffi.Uint8>(12);
    try {
      if (ps(p) == 0 || p[2] == 255 || (p[1] & 128) != 0) return null; // 255 = desconocido, 128 = sin batería
      return (p[2], p[0] == 1);
    } finally {
      pffi.calloc.free(p);
    }
  }
  if (Platform.isLinux) {
    try {
      for (final d in Directory('/sys/class/power_supply').listSync()) {
        final cap = File('${d.path}/capacity');
        if (!d.path.split('/').last.startsWith('BAT') || !cap.existsSync()) continue;
        final st = File('${d.path}/status').readAsStringSync().trim();
        return (int.parse(cap.readAsStringSync().trim()), st != 'Discharging');
      }
    } catch (_) {}
  }
  return null;
}

/// Batería de esta PC para la interfaz: (porcentaje, enchufado) o null si no tiene.
(int, bool)? pcBattery() => _battery();

/// (libres GB, total GB) de la unidad del sistema.
Future<(double, double)?> _systemDisk() async {
  final df = _diskFree;
  if (df != null) {
    final root = '${Platform.environment['SystemDrive'] ?? 'C:'}\\'.toNativeUtf16();
    final a = pffi.calloc<ffi.Uint64>(3);
    try {
      if (df(root, a, a + 1, a + 2) == 0) return null;
      return (a[0] / (1 << 30), a[1] / (1 << 30));
    } finally {
      pffi.calloc.free(root);
      pffi.calloc.free(a);
    }
  }
  try {
    final r = await Process.run('df', ['-Pk', '/']);
    final c = '${r.stdout}'.trim().split('\n').last.trim().split(RegExp(r'\s+'));
    return (int.parse(c[3]) / (1 << 20), int.parse(c[1]) / (1 << 20));
  } catch (_) {
    return null;
  }
}

/// Nombres que devuelve una herramienta (para comparar con la vez anterior).
Future<Set<String>?> _names(String action, String field, String key) async {
  try {
    final r = await Actions.run(action, action == 'list_programs' ? {'all': true} : {});
    if (!r.ok) return null;
    return {for (final x in (r.data[field] as List? ?? const [])) '${(x as Map)[key]}'}..remove('null');
  } catch (_) {
    return null;
  }
}

/// Resumen del día sin IA: tareas hechas y pendientes, pantalla, programas y proyectos.
Future<String> _dailySummary() async {
  final hub = Hub.instance;
  await hub.tasks.load();
  final n = DateTime.now();
  final start = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
  final done = hub.tasks.items.value.where((t) => t['done'] == true && ((t['doneTs'] as num?) ?? 0) >= start).length;
  final pending = hub.tasks.items.value.where((t) => t['done'] != true).length;
  final use = await usageReport(1);
  return '🌙 Tu día: $done tareas hechas, $pending pendientes.${use.$2.isEmpty ? '' : ' ${use.$1}.'}';
}

/// Busca en los últimos 14 días una acción (mismos parámetros) hecha en ≥ 3 días distintos a una hora parecida
/// (± 45 min). Devuelve una sugerencia nueva o null. Las ya sugeridas se apuntan para no repetirlas.
Future<String?> _routineTip() async {
  try {
    final f = File('$kairoDir${Platform.pathSeparator}actions.jsonl');
    if (!await f.exists()) return null;
    final since = DateTime.now().subtract(const Duration(days: 14)).millisecondsSinceEpoch;
    final groups = <String, List<DateTime>>{};
    final desc = <String, String>{};
    for (final l in await f.readAsLines()) {
      try {
        final j = jsonDecode(l) as Map;
        if (((j['ts'] as num?) ?? 0) < since || j['ok'] != true || j['raw'] is! Map) continue;
        final a = '${j['action']}';
        if (a.startsWith('get_') || a.startsWith('list_') || a.startsWith('screen_') || a == 'listening_history') continue; // solo acciones que hacen algo
        final k = '$a ${jsonEncode(j['raw'])}';
        (groups[k] ??= []).add(DateTime.fromMillisecondsSinceEpoch((j['ts'] as num).toInt()));
        desc[k] = '${j['args']}';
      } catch (_) {}
    }
    final doneF = File('$kairoDir${Platform.pathSeparator}routines_seen.json');
    final done = doneF.existsSync() ? {...(jsonDecode(doneF.readAsStringSync()) as List).map((e) => '$e')} : <String>{};
    for (final e in groups.entries) {
      if (done.contains(e.key)) continue;
      final mins = e.value.map((d) => d.hour * 60 + d.minute).toList()..sort();
      final mid = mins[mins.length ~/ 2];
      final near = e.value.where((d) => ((d.hour * 60 + d.minute) - mid).abs() <= 45);
      final days = {for (final d in near) '${d.year}-${d.month}-${d.day}'};
      if (days.length < 3) continue;
      done.add(e.key);
      await doneF.writeAsString(jsonEncode(done.toList()));
      final hh = '${(mid ~/ 60).toString().padLeft(2, '0')}:${(mid % 60).toString().padLeft(2, '0')}';
      return '💡 Rutina detectada: ${days.length} días de estas dos semanas, hacia las $hh, hiciste «${desc[e.key]}». '
          'Puedes automatizarlo en Ajustes › Tareas programadas o decirle a Kairo: «haz eso cada día a las $hh».';
    }
  } catch (_) {}
  return null;
}

extension _Watch on HostServer {
  /// Dispositivos nuevos en la red local (por MAC). Los conocidos se guardan en known_devices.json.
  Future<void> _lanCheck() async {
    try {
      final r = await Actions.run('wifi_devices', {});
      final f = File('$kairoDir${Platform.pathSeparator}known_devices.json');
      final known = f.existsSync() ? {...(jsonDecode(await f.readAsString()) as List).map((e) => '$e')} : <String>{};
      final first = known.isEmpty;
      final now = <String, String>{for (final d in (r.data['devices'] as List? ?? const [])) '${(d as Map)['mac']}': '${d['ip']}'};
      for (final e in now.entries) {
        if (!known.contains(e.key) && !first) _notice('📶 Dispositivo nuevo en tu red: ${e.value} (${e.key}). Si no lo reconoces, revisa tu WiFi.');
      }
      known.addAll(now.keys);
      await f.writeAsString(jsonEncode(known.toList()));
    } catch (_) {}
  }

  void _startWatch() {
    final w = _WatchState();
    Timer.periodic(const Duration(minutes: 1), (_) => unawaited(_tick(w).catchError((Object _) {})));
    // Modo presentación automático: se mira cada 10 s (una llamada a Windows, sin procesos).
    // Modo concentración: cada 4 s se mira el título de la ventana activa.
    var lastFocusMsg = 0;
    Timer.periodic(const Duration(seconds: 4), (_) {
      final until = Actions.focusUntil;
      if (until == null) return;
      if (DateTime.now().isAfter(until)) {
        Actions.focusUntil = null;
        _noticePC('🎯 Fin del modo concentración. ¡Buen trabajo!');
        return;
      }
      final w = _foregroundTitle();
      if (w == null) return;
      final t = w.$2.toLowerCase();
      final hit = Actions.focusBlock.where((b) => t.contains(b)).firstOrNull;
      if (hit == null || t.contains('kairo')) return;
      _showWin?.call(w.$1, 6 /* SW_MINIMIZE */);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastFocusMsg > 60000) {
        lastFocusMsg = now;
        final left = until.difference(DateTime.now()).inMinutes;
        _noticePC('🎯 Modo concentración: aparté «$hit». Quedan $left min.');
      }
    });

    // Con margen: hace falta verlo 3 veces seguidas (30 s) para cambiar, así no parpadea al cambiar de ventana.
    var streak = 0;
    Timer.periodic(const Duration(seconds: 10), (_) {
      final on = HostSettings.instance.get<bool>('presentAuto') && _presentingNow();
      if (on == Actions.presentAuto.value) {
        streak = 0;
        return;
      }
      if (++streak < 3) return;
      streak = 0;
      Actions.presentAuto.value = on;
      _log(on ? 'Modo presentación (automático): avisos ocultos en esta pantalla' : 'Fin del modo presentación');
    });
    // Kairo arranca con la sesión de Windows: eso ya es un inicio de sesión.
    Timer(const Duration(seconds: 40), () {
      if (HostSettings.instance.get<bool>('alertUnlock') && _uptimeMin() < 10) _notice('🔐 Se inició sesión en la PC (${_hhmm(DateTime.now())})');
    });
  }

  int _uptimeMin() {
    try {
      return SysInfo.instance.uptimeMin();
    } catch (_) {
      return 999;
    }
  }

  Future<void> _tick(_WatchState w) async {
    final st = HostSettings.instance;
    final now = DateTime.now();
    // 1) Desbloqueo
    final locked = _pcLocked();
    if (locked != null) {
      if (w.locked == true && !locked && st.get<bool>('alertUnlock')) _notice('🔓 Alguien desbloqueó la PC (${_hhmm(now)})');
      w.locked = locked;
    }
    // 1b) Uso del PC: un minuto más si la sesión está desbloqueada.
    if (locked == false) await _countUsage();
    // 2) Salud, como mucho un aviso de cada tipo por hora (disco: por día).
    if (st.get<bool>('healthAlerts')) {
      bool can(String k, Duration d) {
        final last = w.sent[k];
        if (last != null && now.difference(last) < d) return false;
        w.sent[k] = now;
        return true;
      }

      if (now.minute % 10 == 0) {
        final d = await _systemDisk();
        if (d != null && (d.$1 < 5 || d.$1 / d.$2 < .07) && can('disk', const Duration(hours: 24))) {
          _notice('💾 Disco casi lleno: quedan ${d.$1.toStringAsFixed(1)} GB. Pídele a Kairo «limpia mi PC» para liberar espacio.');
        }
      }
      final b = _battery();
      if (b != null && !b.$2 && b.$1 <= 15 && can('bat', const Duration(hours: 1))) _notice('🔋 Batería de la PC al ${b.$1} %: conéctala al cargador.');
      try {
        final cpu = await SysInfo.instance.cpu();
        w.hot = cpu >= 90 ? w.hot + 1 : 0;
        if (w.hot >= 5 && can('cpu', const Duration(hours: 1))) _notice('🔥 La CPU lleva 5 minutos al ${cpu.round()} %: algo está consumiendo mucho (mira el monitor en vivo).');
      } catch (_) {}
    }
    // 2b) Portátil: plan de ahorro al desenchufar y equilibrado al volver a enchufar (si está activado).
    final bat = _battery();
    if (bat != null) {
      if (w.plugged != null && w.plugged != bat.$2 && st.get<bool>('saverOnUnplug') && Hardware.kind == DeviceKind.laptop) {
        unawaited(Actions.run('set_power_plan', {'plan': bat.$2 ? 'equilibrado' : 'ahorro'}).catchError((Object _) => ActionResult(false, '')));
      }
      w.plugged = bat.$2;
    }
    // 2c) Internet: aviso al volver (cuando está caído no llegaría al móvil por internet).
    if (st.get<bool>('netAlerts')) {
      final on = await _online();
      if (!on) {
        w.netFails++;
        if (w.netFails == 2) w.netDown = now.subtract(const Duration(minutes: 1));
      } else {
        final d = w.netDown;
        if (d != null) {
          _notice('🌐 Internet volvió a las ${_hhmm(now)} tras ${now.difference(d).inMinutes} min caído (desde las ${_hhmm(d)}).');
          await _fireRules('net_back');
        }
        w.netDown = null;
        w.netFails = 0;
      }
    }

    // 2d) Seguridad cada 10 min: programas nuevos, cambios en el inicio de Windows y dispositivos nuevos en la red.
    if (Platform.isWindows && now.minute % 10 == 5) {
      if (st.get<bool>('secAlerts')) {
        final progs = await _names('list_programs', 'programs', 'DisplayName');
        if (progs != null) {
          final prev = w.programs;
          if (prev != null) {
            for (final n in progs.difference(prev).take(5)) {
              _notice('📦 Se instaló un programa nuevo: $n');
            }
          }
          w.programs = progs;
        }
        final start = await _names('startup_items', 'items', 'Name');
        if (start != null) {
          final prev = w.startup;
          if (prev != null) {
            for (final n in start.difference(prev).take(5)) {
              _notice('🚀 Nuevo programa que arranca con Windows: $n. Si no lo reconoces, revísalo.');
            }
          }
          w.startup = start;
        }
      }
      if (st.get<bool>('lanAlerts')) await _lanCheck();
    }

    // 2e) Salud (solo en la pantalla de la PC, con la sesión en uso).
    if (locked == false && _idleMinutes() < 5) {
      w.active++;
      if (st.get<bool>('eyeBreak') && w.active % 20 == 0) _noticePC('👀 Regla 20-20-20: mira algo a unos 6 metros durante 20 segundos.');
      if (st.get<bool>('posture') && w.active % 45 == 0) _noticePC('🪑 Revisa tu postura: espalda recta, hombros relajados y pantalla a la altura de los ojos.');
      if (st.get<bool>('water') && w.active % 60 == 0) _noticePC('💧 Hora de beber agua.');
    } else if (_idleMinutes() >= 10) {
      w.active = 0; // tras una pausa real, se vuelve a contar
    }
    final bed = st.get<String>('bedtime');
    if (bed.isNotEmpty && _hhmm(now) == bed) _noticePC('🌙 Es tu hora de dormir. Guarda lo que tengas abierto; mañana sigues.');

    // 2f) Apagado nocturno: después de la hora, si nadie usa la PC desde hace 30 min y no suena nada.
    if (st.get<bool>('nightOff') && now.hour < 6 && w.nightDone != now.day) {
      final at = st.get<String>('nightOffAt').split(':');
      final atMin = (int.tryParse(at.first) ?? 1) * 60 + (int.tryParse(at.length > 1 ? at[1] : '0') ?? 0);
      if (now.hour * 60 + now.minute >= atMin && _idleMinutes() >= 30 && _media['playing'] != true) {
        w.nightDone = now.day;
        _notice('🌙 Nadie usa la PC: se apaga ahora (apagado nocturno). Tienes 30 s para cancelarlo.');
        await Actions.run('power_action', {'action': 'shutdown'});
      }
    }

    // 2f2) Tareas con fecha: aviso a su hora (una vez).
    try {
      final hub = Hub.instance;
      await hub.tasks.load();
      final ms = now.millisecondsSinceEpoch;
      for (final t in hub.tasks.items.value.where((t) => t['done'] != true && t['reminded'] != true && t['due'] != null && (t['due'] as num) <= ms).toList()) {
        await hub.tasks.update('${t['id']}', {'reminded': true});
        _notice('✅ Tarea: ${t['text']}');
      }
    } catch (_) {}

    // 2f3) Resumen del día (si está activado), a las 21:30.
    if (st.get<bool>('dailySummary') && _hhmm(now) == '21:30') _notice(await _dailySummary());

    // 2g) Rutinas: una vez al día (a partir de las 19:00) se buscan acciones que repites a la misma hora.
    if (now.hour >= 19 && w.routineDay != now.day) {
      w.routineDay = now.day;
      final tip = await _routineTip();
      if (tip != null) _notice(tip);
    }

    // 3) Resumen semanal: el lunes, una vez.
    final wk = '${now.year}-${now.difference(DateTime(now.year)).inDays ~/ 7}';
    if (st.get<bool>('weekly') && now.weekday == DateTime.monday && now.hour >= 8 && st.get<String>('weekKey') != wk) {
      await st.set('weekKey', wk);
      _notice(await _weekly());
    }
  }

  /// Resumen de los últimos 7 días calculado en la PC (sin IA).
  Future<String> _weekly() async {
    final since = DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    var orders = 0;
    final days = <int>{};
    for (final c in await chats.list()) {
      if (((c['updated'] as num?) ?? since) < since) continue;
      final full = await chats.get('${c['id']}');
      for (final m in (full?['messages'] as List? ?? const [])) {
        if (m['role'] == 'user' && m['ts'] is int && (m['ts'] as int) >= since) {
          orders++;
          days.add(DateTime.fromMillisecondsSinceEpoch(m['ts'] as int).weekday);
        }
      }
    }
    final acts = <String, int>{};
    var ok = 0, total = 0;
    try {
      for (final l in await File('$kairoDir${Platform.pathSeparator}actions.jsonl').readAsLines()) {
        try {
          final j = jsonDecode(l) as Map;
          if (((j['ts'] as num?) ?? 0) < since) continue;
          total++;
          if (j['ok'] == true) ok++;
          acts['${j['action']}'] = (acts['${j['action']}'] ?? 0) + 1;
        } catch (_) {}
      }
    } catch (_) {}
    final top = (acts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3).map((e) => '${e.key} (${e.value})').join(', ');
    final use = await usageReport(7);
    final useTxt = use.$2.isEmpty || use.$1.startsWith('Sin uso') ? '' : '\n🖥 ${use.$1}.';
    if (orders == 0 && total == 0) return '📊 Tu semana con Kairo: sin actividad. ¡Pídele algo cuando quieras!$useTxt';
    return '📊 Tu semana con Kairo: $orders órdenes en ${days.length} días, $total acciones'
        '${total > 0 ? ' (${(ok * 100 / total).round()} % bien)' : ''}${top.isEmpty ? '' : '. Lo más usado: $top'}.$useTxt';
  }

  /// Descarga en Descargas/Kairo un enlace enviado desde el móvil. No abre ni ejecuta el archivo.
  Future<Map<String, Object?>> _download(Map<String, dynamic> p) async {
    final u = Uri.tryParse('${p['url'] ?? ''}'.trim());
    if (u == null || (u.scheme != 'https' && u.scheme != 'http') || u.host.isEmpty || '$u'.length > 2000) throw StateError('bad_url');
    if (await publicAddress(u.host) == null) throw StateError('bad_url');
    final s = Platform.pathSeparator;
    final dir = Directory('$userHome${s}Downloads${s}Kairo');
    await dir.create(recursive: true);
    unawaited(() async {
      final c = publicHttp(timeout: const Duration(seconds: 15))..userAgent = 'kairo';
      File? tmp;
      try {
        // Redirecciones a mano: cada salto se comprueba al conectar (red local no) y nunca se baja de https a http.
        var at = u;
        HttpClientResponse r;
        for (var hop = 0;; hop++) {
          final rq = await c.getUrl(at)
            ..followRedirects = false;
          r = await rq.close();
          if (!r.isRedirect) break;
          final loc = r.headers.value('location');
          await r.drain<void>();
          final next = loc == null ? null : at.resolve(loc);
          if (hop >= 5 || next == null || (next.scheme != 'https' && next.scheme != 'http') || (at.scheme == 'https' && next.scheme != 'https')) throw 'redirección no permitida';
          at = next;
        }
        if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
        if (r.contentLength > 4 * (1 << 30)) throw 'más de 4 GB';
        var name = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)''').firstMatch(r.headers.value('content-disposition') ?? '')?[1] ?? '';
        if (name.isEmpty) name = at.pathSegments.where((e) => e.isNotEmpty).lastOrNull ?? 'descarga';
        try {
          name = Uri.decodeComponent(name);
        } catch (_) {}
        name = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
        if (name.isEmpty || name.startsWith('.')) name = 'descarga$name';
        if (name.length > 120) name = name.substring(name.length - 120);
        tmp = File('${dir.path}$s.${DateTime.now().millisecondsSinceEpoch}.part');
        final sink = tmp.openWrite();
        var n = 0;
        await for (final chunk in r) {
          n += chunk.length;
          if (n > 4 * (1 << 30)) throw 'más de 4 GB';
          sink.add(chunk);
        }
        await sink.close();
        var dest = '${dir.path}$s$name';
        final dot = name.lastIndexOf('.');
        for (var i = 1; await File(dest).exists(); i++) {
          dest = dot > 0 ? '${dir.path}$s${name.substring(0, dot)} ($i)${name.substring(dot)}' : '${dir.path}$s$name ($i)';
        }
        await tmp.rename(dest);
        await markFromWeb(dest);
        _notice('⬇ Descargado en la PC: $name (${(n / (1 << 20)).toStringAsFixed(1)} MB, en Descargas/Kairo)');
      } catch (e) {
        try {
          await tmp?.delete();
        } catch (_) {}
        _notice('⬇ No se pudo descargar ${u.host}: $e');
      } finally {
        c.close();
      }
    }());
    return {'started': true};
  }
}

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class _WatchState {
  bool? locked, plugged;
  int netFails = 0, active = 0;
  int? nightDone, routineDay;
  DateTime? netDown;
  Set<String>? programs, startup;
  int hot = 0;
  final sent = <String, DateTime>{};
}
