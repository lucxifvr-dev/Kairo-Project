part of 'actions.dart';

// ───────────── Linux y macOS ─────────────
// Las acciones que en Windows usan PowerShell o user32 tienen aquí su equivalente con las
// herramientas estándar de cada sistema. Las que no tienen equivalente fiable (control de
// pantalla por UI Automation, AnyDesk, planes de energía…) no se ofrecen a la IA.

String get _sep => Platform.isWindows ? '\\' : '/';
String _baseName(String p) => p.split(RegExp(r'[\\/]')).last;
String _parentOf(String p) => p.substring(0, p.lastIndexOf(_sep).clamp(0, p.length));

/// Carpeta de datos de Kairo en cada sistema.
String get kairoDataDir => '$appDataBase${_sep}Kairo';

/// Carpeta de usuario (Documentos, Descargas, Escritorio…) con su nombre real: en Linux puede estar traducida.
String _userDir(String kind) {
  const win = {'DOCUMENTS': 'Documents', 'DOWNLOAD': 'Downloads', 'DESKTOP': 'Desktop', 'PICTURES': 'Pictures', 'MUSIC': 'Music', 'VIDEOS': 'Videos'};
  if (Platform.isLinux) {
    try {
      final r = Process.runSync('xdg-user-dir', [kind]);
      final p = '${r.stdout}'.trim();
      if (r.exitCode == 0 && p.startsWith('/') && p != _home) return p;
    } catch (_) {}
  }
  return '$_home$_sep${win[kind] ?? kind}';
}

/// Acciones que no existen fuera de Windows.
const _windowsOnly = {
  'screen_read', 'screen_click', 'screen_type', 'screen_find', 'screen_scroll', 'screen_key', 'screen_capture', 'screen_click_at',
  'open_installed_app', 'list_windows', 'set_brightness', 'open_night_light', 'list_audio_outputs', 'set_audio_output',
  'list_hung_apps', 'close_app', 'set_power_plan', 'anydesk_connect', 'get_network_status', 'read_document', 'notify_when',
  'clean_pc_preview', 'clean_pc',
  'disk_health', 'check_updates', 'update_program', 'uninstall_program', 'list_processes', 'open_ports', 'monitor_off',
  'wifi_devices', 'startup_items', 'list_programs', 'zip_files', 'unzip_file', 'screen_ocr', 'focus_mode', 'list_app_volumes', 'set_app_volume', 'list_microphones', 'set_microphone', 'gpu_status', 'bluetooth', 'display_info', 'set_resolution',
};

bool _available(String name) => Platform.isWindows || !_windowsOnly.contains(name);

/// Ruta validada en Linux/macOS (misma política que en Windows: solo Documentos, Descargas y Escritorio).
String? _resolvePosix(Object? v) {
  var p = '$v'.trim().replaceAll('\\', '/');
  if (p.isEmpty || p.length > 400 || p.contains('..') || RegExp(r'[\x00-\x1F]').hasMatch(p)) return null;
  final m = RegExp(r'^(documents|downloads|desktop)(/.*)?$', caseSensitive: false).firstMatch(p);
  if (m != null) p = '${_roots[const ['documents', 'downloads', 'desktop'].indexOf(m.group(1)!.toLowerCase())]}${m.group(2) ?? ''}';
  if (!p.startsWith('/')) return null;
  p = p.replaceAll(RegExp(r'/+$'), '');
  String? root;
  for (final r in _roots) {
    if (p == r || p.startsWith('$r/')) root = r;
  }
  if (root == null) return null;
  var cur = root;
  for (final part in p.substring(root.length).split('/').where((x) => x.isNotEmpty)) {
    cur = '$cur/$part';
    if (FileSystemEntity.typeSync(cur, followLinks: false) == FileSystemEntityType.link) return null;
  }
  try {
    final real = (FileSystemEntity.typeSync(p) == FileSystemEntityType.notFound ? File(p).parent : File(p)).resolveSymbolicLinksSync();
    final roots = [for (final r in _roots) Directory(r).existsSync() ? Directory(r).resolveSymbolicLinksSync() : r];
    if (!roots.any((r) => real == r || real.startsWith('$r/'))) return null;
  } catch (_) {}
  return p;
}

/// Ejecuta el primer programa disponible de la lista. Devuelve su salida o lanza error.
Future<String> _sh(List<List<String>> tries) async {
  Object? last;
  for (final t in tries) {
    try {
      final r = await Process.run(t.first, t.sublist(1), stdoutEncoding: utf8);
      if (r.exitCode == 0) return '${r.stdout}'.trim();
      last = '${r.stderr}'.trim();
    } catch (e) {
      last = e; // el programa no está instalado
    }
  }
  throw Exception('${last ?? 'sin herramienta disponible'}'.split('\n').first);
}

Future<void> _openWith(String target) => Process.start(Platform.isMacOS ? 'open' : 'xdg-open', [target], mode: ProcessStartMode.detached);

final _posixActs = <String, Future<ActionResult> Function(Map<String, dynamic>)>{
  'get_battery': (a) async {
    if (Platform.isMacOS) {
      final m = RegExp(r'(\d+)%').firstMatch(await _sh([['pmset', '-g', 'batt']]));
      return m == null ? ActionResult(false, 'Este equipo no tiene batería') : ActionResult(true, 'Batería: ${m[1]} %', {'percent': int.parse(m[1]!)});
    }
    final d = Directory('/sys/class/power_supply');
    if (await d.exists()) {
      await for (final e in d.list()) {
        final f = File('${e.path}/capacity');
        if (_baseName(e.path).startsWith('BAT') && await f.exists()) {
          final p = int.parse((await f.readAsString()).trim());
          return ActionResult(true, 'Batería: $p %', {'percent': p});
        }
      }
    }
    return ActionResult(false, 'Este equipo no tiene batería');
  },
  'get_disk_usage': (a) async {
    final lines = (await _sh([['df', '-Pk']])).split('\n').skip(1);
    final l = <Map<String, Object?>>[];
    for (final x in lines) {
      final c = x.trim().split(RegExp(r'\s+'));
      if (c.length < 6 || !c[0].startsWith('/dev/') || c[5].startsWith('/boot') || c[5].startsWith('/snap') || c[5].startsWith('/System/Volumes/')) continue;
      final total = int.parse(c[1]) ~/ (1 << 20), free = int.parse(c[3]) ~/ (1 << 20);
      l.add({'drive': c[5], 'total_gb': total, 'free_gb': free});
    }
    return ActionResult(true, l.map((e) => '${e['drive']}: ${e['free_gb']} GB libres de ${e['total_gb']} GB').join(' · '), {'disks': l});
  },
  'get_volume': (a) async {
    final v = await _posixVolume();
    return ActionResult(true, 'Volumen: $v %', {'percent': v});
  },
  'set_volume': (a) async {
    final p = _int(a['percent']);
    if (p == null || p < 0 || p > 100) return ActionResult(false, 'Volumen no válido (0-100)');
    if (Platform.isMacOS) {
      await _sh([['osascript', '-e', 'set volume output volume $p']]);
    } else {
      await _sh([['pactl', 'set-sink-volume', '@DEFAULT_SINK@', '$p%'], ['amixer', '-q', 'sset', 'Master', '$p%']]);
    }
    final real = await _posixVolume();
    final ok = (real - p).abs() <= 1;
    return ActionResult(ok, ok ? 'Volumen al $real % (comprobado)' : 'Pedí $p % pero el volumen está en $real %', {'percent': real});
  },
  'open_url': (a) async {
    final s = '${a['url']}';
    final u = Uri.tryParse(s);
    if (u == null || (u.scheme != 'http' && u.scheme != 'https') || u.host.isEmpty || s.length > 2000 || RegExp(r'\s').hasMatch(s)) {
      return ActionResult(false, 'Dirección no válida (solo http/https)');
    }
    await _openWith(u.toString());
    return ActionResult(true, 'Pedí abrir ${u.host} en el navegador (sin verificar)');
  },
  'open_folder': (a) async {
    const known = {'documents': 'DOCUMENTS', 'downloads': 'DOWNLOAD', 'desktop': 'DESKTOP', 'pictures': 'PICTURES', 'music': 'MUSIC', 'videos': 'VIDEOS'};
    final f = '${a['folder']}'.trim();
    final k = known[f.toLowerCase()];
    final path = k != null ? _userDir(k) : f;
    if (!path.startsWith('/') || path.contains('..') || !await Directory(path).exists()) return ActionResult(false, 'Carpeta no encontrada o no permitida');
    await _openWith(path);
    return ActionResult(true, 'Pedí abrir la carpeta $path (sin verificar)');
  },
  'lock_screen': (a) async {
    if (Platform.isMacOS) {
      await _sh([['pmset', 'displaysleepnow']]);
    } else {
      await _sh([['loginctl', 'lock-session'], ['xdg-screensaver', 'lock'], ['gnome-screensaver-command', '-l'], ['dm-tool', 'lock']]);
    }
    return ActionResult(true, 'Pedí bloquear la pantalla (sin verificar)');
  },
  'open_app': (a) async {
    final n = '${a['name']}'.toLowerCase().trim();
    const mac = {'calculadora': 'Calculator', 'bloc de notas': 'TextEdit', 'explorador de archivos': 'Finder', 'administrador de tareas': 'Activity Monitor', 'paint': 'Preview'};
    const linux = {
      'calculadora': ['gnome-calculator', 'kcalc', 'galculator', 'xcalc'],
      'bloc de notas': ['gnome-text-editor', 'gedit', 'kate', 'mousepad', 'xed', 'pluma'],
      'explorador de archivos': ['nautilus', 'dolphin', 'thunar', 'nemo', 'pcmanfm'],
      'administrador de tareas': ['gnome-system-monitor', 'plasma-systemmonitor', 'ksysguard', 'xfce4-taskmanager'],
      'paint': ['pinta', 'kolourpaint', 'drawing', 'gimp'],
    };
    if (Platform.isMacOS) {
      final app = mac[n];
      if (app == null) return ActionResult(false, 'Programa no permitido');
      await _sh([['open', '-a', app]]);
      return ActionResult(true, 'Abierto: $app');
    }
    final opts = linux[n];
    if (opts == null) return ActionResult(false, 'Programa no permitido');
    for (final exe in opts) {
      try {
        await Process.start(exe, const [], mode: ProcessStartMode.detached);
        return ActionResult(true, 'Pedí abrir $n ($exe, sin verificar)');
      } catch (_) {}
    }
    return ActionResult(false, 'No encontré ningún programa instalado para «$n»');
  },
  'media_control': (a) async {
    const cmd = {'play_pause': 'play-pause', 'next': 'next', 'previous': 'previous', 'stop': 'stop'};
    final c = cmd['${a['action']}'];
    if (c == null) return ActionResult(false, 'Acción multimedia no válida');
    if (Platform.isMacOS) {
      const as = {'play-pause': 'playpause', 'next': 'next track', 'previous': 'previous track', 'stop': 'pause'};
      await _sh([['osascript', '-e', 'if application "Spotify" is running then tell application "Spotify" to ${as[c]}'], ['osascript', '-e', 'tell application "Music" to ${as[c]}']]);
    } else {
      await _sh([['playerctl', c]]);
    }
    return ActionResult(true, 'Pedí «${a['action']}» al reproductor (sin verificar)');
  },
  'power_action': (a) async {
    switch ('${a['action']}') {
      case 'shutdown':
        if (Platform.isMacOS) {
          await _sh([['osascript', '-e', 'tell application "System Events" to shut down']]);
          return ActionResult(true, 'Pedí apagar el Mac (las apps pueden pedir guardar)');
        }
        await _sh([['shutdown', '-h', '+1'], ['systemctl', 'poweroff']]);
        return ActionResult(true, 'El equipo se apagará en 1 minuto (se puede cancelar)');
      case 'restart':
        if (Platform.isMacOS) {
          await _sh([['osascript', '-e', 'tell application "System Events" to restart']]);
          return ActionResult(true, 'Pedí reiniciar el Mac (las apps pueden pedir guardar)');
        }
        await _sh([['shutdown', '-r', '+1'], ['systemctl', 'reboot']]);
        return ActionResult(true, 'El equipo se reiniciará en 1 minuto (se puede cancelar)');
      case 'sleep':
        await _sh(Platform.isMacOS ? [['pmset', 'sleepnow']] : [['systemctl', 'suspend']]);
        return ActionResult(true, 'Pedí suspender el equipo (sin verificar)');
      default:
        return ActionResult(false, 'Acción de energía no válida');
    }
  },
  'cancel_shutdown': (a) async {
    if (Platform.isMacOS) return ActionResult(false, 'En macOS el apagado no se programa: no hay nada que cancelar');
    try {
      await _sh([['shutdown', '-c']]);
      return ActionResult(true, 'Apagado cancelado');
    } catch (_) {
      return ActionResult(false, 'No había ningún apagado programado');
    }
  },
  'get_clipboard': (a) async {
    final t = await _sh(Platform.isMacOS ? [['pbpaste']] : [['wl-paste', '--no-newline'], ['xclip', '-o', '-selection', 'clipboard'], ['xsel', '-ob']]);
    if (t.isEmpty) return ActionResult(true, 'El portapapeles está vacío o no contiene texto');
    return ActionResult(true, 'Portapapeles leído (${t.length} caracteres)',
        {'content': t.length > 2000 ? t.substring(0, 2000) : t, 'truncated': t.length > 2000, 'warning': _dataWarn});
  },
  'set_clipboard': (a) async {
    final t = '${a['text'] ?? ''}';
    if (t.isEmpty || t.length > 5000) return ActionResult(false, 'Texto vacío o demasiado largo');
    for (final c in Platform.isMacOS ? [['pbcopy']] : [['wl-copy'], ['xclip', '-selection', 'clipboard'], ['xsel', '-ib']]) {
      try {
        final p = await Process.start(c.first, c.sublist(1));
        p.stdin.add(utf8.encode(t));
        await p.stdin.close();
        if (await p.exitCode == 0) return ActionResult(true, 'Copiado al portapapeles (${t.length} caracteres)');
      } catch (_) {}
    }
    return ActionResult(false, 'No hay herramienta de portapapeles (instala wl-clipboard o xclip)');
  },
  'delete_to_recycle': (a) async {
    final p = _resolve(a['path']);
    if (p == null || _isRoot(p)) return ActionResult(false, _badPath);
    if (!await Directory(p).exists() && !await File(p).exists()) return ActionResult(false, 'No encontrado');
    if (Platform.isMacOS) {
      // La ruta va como argumento, nunca dentro del código del script.
      await _sh([['osascript', '-e', 'on run argv', '-e', 'tell application "Finder" to delete (POSIX file (item 1 of argv) as alias)', '-e', 'end run', p]]);
    } else {
      await _sh([['gio', 'trash', '--', p], ['kioclient5', 'move', p, 'trash:/'], ['trash-put', '--', p]]);
    }
    final gone = !await Directory(p).exists() && !await File(p).exists();
    return ActionResult(gone, gone ? 'Enviado a la Papelera: $p (comprobado)' : 'No se pudo enviar a la Papelera: $p');
  },
};

Future<int> _posixVolume() async {
  if (Platform.isMacOS) return int.parse(await _sh([['osascript', '-e', 'output volume of (get volume settings)']]));
  final out = await _sh([['pactl', 'get-sink-volume', '@DEFAULT_SINK@'], ['amixer', 'get', 'Master']]);
  final m = RegExp(r'(\d+)%').firstMatch(out);
  if (m == null) throw Exception('No pude leer el volumen');
  return int.parse(m[1]!);
}
