part of 'actions.dart';

// ─────────────── Herramientas añadidas en 1.1 ───────────────
// Todas validan sus parámetros; las que cambian algo delicado piden confirmación.

final _extraActs = <_Act>[
  _Act('listening_history',
      'Historial de lo que sonó en la PC (Spotify, navegador…), con fecha y hora. Úsalo para «¿qué canción escuché anoche?» o «¿qué puse esta mañana?».',
      _listening,
      props: {
        'hours': {'type': 'integer', 'description': 'Cuántas horas hacia atrás mirar (por defecto 24, máximo 720)'},
        'search': {'type': 'string', 'description': 'Filtrar por texto en canción o artista (opcional)'},
      }),
  _Act('get_system_stats', 'Estado en vivo del PC: uso de CPU y RAM, tiempo encendido y los 5 programas que más memoria usan.', _sysStats),
  _Act('get_network_status', 'Estado de la red: conexión a internet (ping), IP local, wifi y Tailscale.', _netStatus),
  _Act('set_brightness', 'Fija el brillo de la pantalla (0-100). Solo funciona en pantallas que lo permiten (portátiles y algunos monitores).', _brightness,
      props: {'percent': {'type': 'integer', 'description': 'Brillo de 0 a 100'}}, required: ['percent']),
  _Act('open_night_light', 'Abre el ajuste de Luz nocturna (modo noche) de Windows.', (a) async {
    await Process.run('explorer.exe', ['ms-settings:nightlight']);
    return ActionResult(true, 'Abierto el ajuste de Luz nocturna');
  }),
  _Act('list_audio_outputs', 'Lista las salidas de audio (altavoces, cascos) y cuál es la predeterminada.', _audioList),
  _Act('set_audio_output', 'Cambia la salida de audio predeterminada por su nombre (o parte del nombre), p. ej. "auriculares".', _audioSet,
      props: {'name': {'type': 'string', 'description': 'Nombre o parte del nombre de la salida'}}, required: ['name']),
  _Act('list_hung_apps', 'Lista los programas con ventana que no responden (colgados).', _hung),
  _Act('close_app', 'Cierra un programa por su nombre de proceso (p. ej. "chrome"). Primero intenta cerrarlo con normalidad; force=true lo fuerza. El usuario debe confirmarlo.', _closeApp,
      props: {
        'name': {'type': 'string', 'description': 'Nombre del proceso sin .exe'},
        'force': {'type': 'boolean', 'description': 'Forzar el cierre (se puede perder trabajo sin guardar)'},
      },
      required: ['name'],
      risk: Risk.confirm,
      describe: (a) => '${a['force'] == true ? 'Forzar el cierre de' : 'Cerrar'} «${_short(a['name'])}»'),
  _Act('set_power_plan', 'Cambia el plan de energía de Windows: alto_rendimiento, equilibrado o ahorro.', _powerPlan,
      props: {'plan': {'type': 'string', 'enum': ['alto_rendimiento', 'equilibrado', 'ahorro']}}, required: ['plan']),
  _Act('set_clipboard', 'Copia un texto al portapapeles del PC (máx. 5000 caracteres), p. ej. un texto corregido o traducido para pegarlo.', _setClip,
      props: {'text': {'type': 'string'}}, required: ['text']),
  _Act('get_weather', 'Tiempo actual y previsión de hoy (Open-Meteo, gratis). Sin city usa la ciudad de Ajustes.', _weather,
      props: {'city': {'type': 'string', 'description': 'Ciudad (opcional)'}}),
  _Act('read_document', 'Lee el texto de un documento Word (.docx) o PDF de Documentos, Descargas o Escritorio para resumirlo, traducirlo o responder sobre él. Los PDF escaneados se leen con OCR de Windows (más lento). El texto de los PDF viene marcado por páginas («--- Página N ---»): al responder, cita la página de donde sale cada dato.', _readDoc,
      props: {'path': _pathProp, 'pages': {'type': 'integer', 'description': 'Máximo de páginas PDF (por defecto 10)'}}, required: ['path']),
  // Notas y recordatorios
  _Act('add_note', 'Guarda una nota rápida (p. ej. "comprar RAM").', (a) async {
    final t = '${a['text'] ?? ''}'.trim();
    if (t.isEmpty || t.length > 1000) return ActionResult(false, 'Nota vacía o demasiado larga');
    await Hub.instance.notes.add({'text': t});
    return ActionResult(true, 'Nota guardada: ${_short(t)}');
  }, props: {'text': {'type': 'string'}}, required: ['text']),
  _Act('list_notes', 'Devuelve las notas rápidas guardadas.', (a) async {
    await Hub.instance.notes.load();
    final l = Hub.instance.notes.items.value;
    return ActionResult(true, '${l.length} notas', {'notes': [for (final n in l.reversed.take(50)) {'id': n['id'], 'text': n['text']}]});
  }),
  _Act('delete_note', 'Borra una nota rápida por su id (de list_notes).', (a) async {
    final ok = await Hub.instance.notes.remove('${a['id']}');
    return ActionResult(ok, ok ? 'Nota borrada' : 'No existe esa nota');
  }, props: {'id': {'type': 'string'}}, required: ['id']),
  _Act('set_reminder', 'Crea un recordatorio que avisa en el móvil y el PC: a una hora (HH:MM, hoy o mañana) o dentro de X minutos.', _reminder,
      props: {
        'text': {'type': 'string'},
        'time': {'type': 'string', 'description': 'Hora HH:MM (opcional)'},
        'minutes': {'type': 'integer', 'description': 'Minutos desde ahora (opcional)'},
      },
      required: ['text']),
  _Act('start_timer', 'Inicia un temporizador que avisa al terminar.', (a) async {
    final m = num.tryParse('${a['minutes']}');
    if (m == null || m <= 0 || m > 720) return ActionResult(false, 'Minutos no válidos (1-720)');
    final label = '${a['label'] ?? 'Temporizador'}';
    Hub.instance.addTimer(_short(label), Duration(seconds: (m * 60).round()), done: '⏰ ${_short(label)}: tiempo cumplido');
    return ActionResult(true, 'Temporizador de $m min iniciado');
  }, props: {'minutes': {'type': 'number'}, 'label': {'type': 'string'}}, required: ['minutes']),
  _Act('start_pomodoro', 'Inicia un pomodoro (trabajo/descanso) con avisos en cada cambio.', (a) async {
    final w = int.tryParse('${a['work'] ?? 25}') ?? 25, r = int.tryParse('${a['rest'] ?? 5}') ?? 5, n = int.tryParse('${a['rounds'] ?? 4}') ?? 4;
    if (w < 1 || w > 120 || r < 1 || r > 60 || n < 1 || n > 12) return ActionResult(false, 'Valores no válidos');
    Hub.instance.pomodoro(w, r, n);
    return ActionResult(true, 'Pomodoro iniciado: $w min de trabajo, $r de descanso, $n rondas');
  }, props: {'work': {'type': 'integer'}, 'rest': {'type': 'integer'}, 'rounds': {'type': 'integer'}}),
  _Act('notify_when', 'Avisa al móvil cuando ocurra algo: process_exit (un programa se cierra), downloads_done (la red queda en reposo, p. ej. termina una descarga de Steam), cpu_idle, o file_exists (aparece un archivo en Documentos/Descargas/Escritorio).', _notifyWhen,
      props: {
        'condition': {'type': 'string', 'enum': ['process_exit', 'downloads_done', 'cpu_idle', 'file_exists']},
        'target': {'type': 'string', 'description': 'Proceso o ruta, según la condición'},
        'message': {'type': 'string', 'description': 'Texto del aviso'},
        'then': {'type': 'string', 'description': 'Opcional: orden para Kairo cuando ocurra (encadenar tareas: «cuando termine la descarga, apaga el volumen»). Respeta los permisos.'},
      },
      required: ['condition']),
  _Act('run_recipe', 'Ejecuta una receta o modo guardado por su nombre (p. ej. "Modo juego"). Se ejecuta paso a paso respetando los permisos.', (a) async {
    final f = Hub.instance.runRecipe;
    if (f == null) return ActionResult(false, 'Las recetas no están disponibles');
    return ActionResult(true, await f('${a['name']}'));
  }, props: {'name': {'type': 'string'}}, required: ['name']),
  _Act('anydesk_connect', 'Abre AnyDesk, devuelve su ID y acepta automáticamente la próxima conexión entrante durante 90 s, para que el usuario controle el PC desde el móvil. El usuario debe confirmarlo.', _anydesk,
      risk: Risk.confirm, describe: (a) => 'Abrir AnyDesk y aceptar la próxima conexión entrante (90 s)'),
];

String _num(num v) => v.toStringAsFixed(v.abs() >= 10 ? 0 : 1);

Future<ActionResult> _sysStats(Map<String, dynamic> a) async {
  final out = await _ps(r'''
$c = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
$o = Get-CimInstance Win32_OperatingSystem
$p = Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5 @{n='n';e={$_.ProcessName}}, @{n='mb';e={[int]($_.WorkingSet64/1MB)}}
@{cpu=$c; total=[int]($o.TotalVisibleMemorySize/1024); free=[int]($o.FreePhysicalMemory/1024); up=[int]((Get-Date) - $o.LastBootUpTime).TotalMinutes; top=@($p)} | ConvertTo-Json -Compress -Depth 3
''');
  final j = jsonDecode(out) as Map<String, dynamic>;
  final total = (j['total'] as num).toDouble(), free = (j['free'] as num).toDouble();
  final used = total - free;
  final up = (j['up'] as num).toInt();
  final top = [for (final x in j['top'] as List) '${x['n']} ${x['mb']} MB'];
  return ActionResult(true, 'CPU ${_num(j['cpu'] as num)} % · RAM ${_num(used / 1024)}/${_num(total / 1024)} GB · encendido ${up ~/ 60} h ${up % 60} min', {
    'cpu_percent': j['cpu'],
    'ram_used_mb': used.round(),
    'ram_total_mb': total.round(),
    'uptime_min': up,
    'top_memory': top,
  });
}

Future<ActionResult> _netStatus(Map<String, dynamic> a) async {
  final out = await _ps(r'''
$ping = Test-Connection 1.1.1.1 -Count 2 -ErrorAction SilentlyContinue | Measure-Object -Property ResponseTime -Average
$ip = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127|169\.254|100\.)' -and $_.PrefixOrigin -ne 'WellKnown' } | Select-Object -First 1).IPAddress
$m = (netsh wlan show interfaces 2>$null) | Select-String '^\s+SSID\s+:\s*(.+)$' | Select-Object -First 1
$ssid = if ($m) { $m.Matches[0].Groups[1].Value.Trim() } else { '' }
$ts = ''
try { $ts = (& tailscale status --json 2>$null | ConvertFrom-Json).BackendState } catch {}
@{ok=($ping.Count -gt 0); ms=[int]$ping.Average; ip=$ip; ssid=$ssid; ts=$ts} | ConvertTo-Json -Compress
''');
  final j = jsonDecode(out) as Map<String, dynamic>;
  final ok = j['ok'] == true;
  final ts = '${j['ts'] ?? ''}';
  return ActionResult(true,
      '${ok ? 'Internet OK (${j['ms']} ms)' : 'Sin internet'} · IP ${j['ip'] ?? '?'}${'${j['ssid'] ?? ''}'.isEmpty ? ' · cable' : ' · wifi ${j['ssid']}'} · Tailscale ${ts.isEmpty ? 'no detectado' : ts == 'Running' ? 'activo' : ts}',
      {'internet': ok, 'ping_ms': j['ms'], 'ip': j['ip'], 'wifi': j['ssid'], 'tailscale': ts});
}

Future<ActionResult> _brightness(Map<String, dynamic> a) async {
  final p = int.tryParse('${a['percent']}');
  if (p == null || p < 0 || p > 100) return ActionResult(false, 'Brillo no válido (0-100)');
  final out = await _ps('''
\$m = Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue
if (-not \$m) { 'NO' } else { \$m | ForEach-Object { Invoke-CimMethod -InputObject \$_ -MethodName WmiSetBrightness -Arguments @{Timeout=1; Brightness=$p} | Out-Null }; 'OK' }
''');
  if (out.trim() != 'OK') {
    return ActionResult(false, 'Esta pantalla no permite cambiar el brillo desde Windows (los monitores de escritorio suelen ajustarse con sus botones)');
  }
  return ActionResult(true, 'Brillo al $p %');
}

const _audioDevCs = r'''
using System; using System.Runtime.InteropServices; using System.Collections.Generic;
[StructLayout(LayoutKind.Sequential)] public struct PKEY { public Guid g; public int p; }
[StructLayout(LayoutKind.Sequential)] public struct PV { public ushort vt; public ushort r1, r2, r3; public IntPtr p; public IntPtr p2; }
[Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IPS { int Count(out int c); int At(int i, out PKEY k); int Get(ref PKEY k, out PV v); }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IDev { int Act(); int Open(int a, out IPS s); int Id([MarshalAs(UnmanagedType.LPWStr)] out string id); }
[Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ICol { int Count(out int c); int Item(int i, out IDev d); }
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IEnum { int Enum(int flow, int mask, out ICol c); int Def(int flow, int role, out IDev d); }
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMEnum {}
[Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IPolicy { int a(); int b(); int c(); int d(); int e(); int f(); int g(); int h(); int i(); int j(); int SetDef([MarshalAs(UnmanagedType.LPWStr)] string id, int role); }
[ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class PolicyClient {}
public static class KAud {
  public static List<string[]> List() {
    var e = (IEnum)new MMEnum(); ICol c; e.Enum(0, 1, out c); int n; c.Count(out n);
    IDev d0; string def = ""; if (e.Def(0, 1, out d0) == 0) d0.Id(out def);
    var r = new List<string[]>();
    for (int i = 0; i < n; i++) { IDev d; c.Item(i, out d); string id; d.Id(out id); IPS s; d.Open(0, out s);
      var k = new PKEY { g = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), p = 14 }; PV v; s.Get(ref k, out v);
      r.Add(new[] { id, Marshal.PtrToStringUni(v.p), id == def ? "1" : "0" }); }
    return r;
  }
  public static void Set(string id) { var p = (IPolicy)new PolicyClient(); for (int r = 0; r < 3; r++) p.SetDef(id, r); }
}
''';

Future<List<List<String>>> _audioDevs() async {
  final out = await _ps("Add-Type -TypeDefinition @'\n$_audioDevCs\n'@\n[KAud]::List() | ForEach-Object { \$_ -join '|' }");
  return [for (final l in out.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty)) l.split('|')];
}

Future<ActionResult> _audioList(Map<String, dynamic> a) async {
  final d = await _audioDevs();
  if (d.isEmpty) return ActionResult(false, 'No hay salidas de audio activas');
  return ActionResult(true, d.map((x) => '${x[2] == '1' ? '● ' : ''}${x[1]}').join(' · '), {
    'outputs': [for (final x in d) {'name': x[1], 'default': x[2] == '1'}]
  });
}

Future<ActionResult> _audioSet(Map<String, dynamic> a) async {
  final q = '${a['name'] ?? ''}'.trim().toLowerCase();
  if (q.isEmpty || q.length > 80) return ActionResult(false, 'Nombre no válido');
  final d = await _audioDevs();
  final m = d.where((x) => x[1].toLowerCase().contains(q)).toList();
  if (m.isEmpty) return ActionResult(false, 'No encuentro una salida que contenga "$q". Disponibles: ${d.map((x) => x[1]).join(', ')}');
  if (m.length > 1) return ActionResult(false, 'Hay varias que coinciden: ${m.map((x) => x[1]).join(', ')}. Sé más concreto.');
  if (!RegExp(r'^\{[0-9a-fA-F.\-}{]+$').hasMatch(m.first[0])) return ActionResult(false, 'Identificador de dispositivo inesperado');
  await _ps("Add-Type -TypeDefinition @'\n$_audioDevCs\n'@\n[KAud]::Set(${_q(m.first[0])})");
  final now = await _audioDevs();
  final ok = now.any((x) => x[0] == m.first[0] && x[2] == '1');
  return ActionResult(ok, ok ? 'Salida de audio: ${m.first[1]} (comprobado)' : 'No se pudo cambiar la salida de audio');
}

Future<ActionResult> _hung(Map<String, dynamic> a) async {
  final out = await _ps(r"Get-Process | Where-Object { $_.MainWindowHandle -ne 0 -and -not $_.Responding } | ForEach-Object { $_.ProcessName + '|' + $_.MainWindowTitle }");
  final l = out.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  if (l.isEmpty) return ActionResult(true, 'Ningún programa colgado');
  return ActionResult(true, 'No responden: ${l.map((e) => e.split('|').first).join(', ')}', {'hung': l});
}

const _protectedProcs = {
  'system', 'idle', 'csrss', 'wininit', 'winlogon', 'lsass', 'services', 'smss', 'svchost', 'dwm', 'explorer', 'fontdrvhost',
  'msmpeng', 'securityhealthservice', 'tailscaled', 'tailscale-ipn', 'kairo', 'registry', 'sihost', 'ctfmon', 'spoolsv',
};

Future<ActionResult> _closeApp(Map<String, dynamic> a) async {
  final n = '${a['name'] ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\.exe$'), '');
  if (!RegExp(r'^[a-z0-9 ._\-]{1,60}$').hasMatch(n)) return ActionResult(false, 'Nombre de proceso no válido');
  if (_protectedProcs.contains(n)) return ActionResult(false, 'Proceso del sistema protegido: Kairo no lo cierra');
  final force = a['force'] == true;
  final out = await _ps('''
\$p = Get-Process -Name ${_q(n)} -ErrorAction SilentlyContinue
if (-not \$p) { 'NONE' } else {
  ${force ? '\$p | Stop-Process -Force' : '\$p | ForEach-Object { [void]\$_.CloseMainWindow() }'}
  Start-Sleep -Milliseconds 2500
  if (Get-Process -Name ${_q(n)} -ErrorAction SilentlyContinue) { 'ALIVE' } else { 'GONE' }
}''');
  return switch (out.trim()) {
    'NONE' => ActionResult(false, 'No hay ningún proceso "$n" abierto'),
    'GONE' => ActionResult(true, '"$n" cerrado (comprobado)'),
    _ => ActionResult(false, force ? 'No se pudo cerrar "$n"' : '"$n" sigue abierto (quizá pide guardar). Puedes forzarlo con force=true'),
  };
}

Future<ActionResult> _powerPlan(Map<String, dynamic> a) async {
  final alias = switch ('${a['plan']}') { 'alto_rendimiento' => 'SCHEME_MIN', 'equilibrado' => 'SCHEME_BALANCED', 'ahorro' => 'SCHEME_MAX', _ => '' };
  if (alias.isEmpty) return ActionResult(false, 'Plan no válido');
  final r = await Process.run('powercfg', ['/setactive', alias]);
  if (r.exitCode != 0) return ActionResult(false, 'Windows no permitió cambiar el plan de energía');
  return ActionResult(true, 'Plan de energía: ${'${a['plan']}'.replaceAll('_', ' ')}');
}

Future<ActionResult> _setClip(Map<String, dynamic> a) async {
  final t = '${a['text'] ?? ''}';
  if (t.isEmpty || t.length > 5000) return ActionResult(false, 'Texto vacío o demasiado largo');
  await _ps('Set-Clipboard -Value ${_q(t)}');
  return ActionResult(true, 'Copiado al portapapeles (${t.length} caracteres)');
}

const _wmo = {
  0: 'despejado', 1: 'casi despejado', 2: 'parcialmente nublado', 3: 'nublado', 45: 'niebla', 48: 'niebla con escarcha',
  51: 'llovizna débil', 53: 'llovizna', 55: 'llovizna intensa', 61: 'lluvia débil', 63: 'lluvia', 65: 'lluvia fuerte',
  71: 'nieve débil', 73: 'nieve', 75: 'nieve fuerte', 80: 'chubascos', 81: 'chubascos', 82: 'chubascos fuertes', 95: 'tormenta', 96: 'tormenta con granizo', 99: 'tormenta con granizo',
};

Future<Map<String, dynamic>> _getJson(Uri u) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final r = await (await c.getUrl(u)).close().timeout(const Duration(seconds: 10));
    final b = await utf8.decodeStream(r);
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(b) as Map<String, dynamic>;
  } finally {
    c.close();
  }
}

Future<ActionResult> _weather(Map<String, dynamic> a) async {
  var city = '${a['city'] ?? ''}'.trim();
  if (city.isEmpty) city = HostSettings.instance.get<String>('city');
  if (city.isEmpty) return ActionResult(false, 'No sé tu ciudad: indícala en Ajustes › Personalización o dímela');
  if (city.length > 80) return ActionResult(false, 'Ciudad no válida');
  final g = await _getJson(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {'name': city, 'count': '1', 'language': 'es'}));
  final r = (g['results'] as List?)?.firstOrNull as Map?;
  if (r == null) return ActionResult(false, 'No encuentro la ciudad "$city"');
  final f = await _getJson(Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '${r['latitude']}',
    'longitude': '${r['longitude']}',
    'current': 'temperature_2m,weather_code,wind_speed_10m',
    'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code',
    'timezone': 'auto',
    'forecast_days': '1',
  }));
  final cur = f['current'] as Map, d = f['daily'] as Map;
  final desc = _wmo[(cur['weather_code'] as num).toInt()] ?? 'variable';
  final label = '${r['name']}: ${cur['temperature_2m']} °C, $desc · hoy ${(d['temperature_2m_min'] as List).first}–${(d['temperature_2m_max'] as List).first} °C, lluvia ${(d['precipitation_probability_max'] as List).first} %';
  return ActionResult(true, label, {
    'city': r['name'], 'now_c': cur['temperature_2m'], 'sky': desc, 'min': (d['temperature_2m_min'] as List).first,
    'max': (d['temperature_2m_max'] as List).first, 'rain': (d['precipitation_probability_max'] as List).first,
  });
}

Future<ActionResult> _readDoc(Map<String, dynamic> a) async {
  final p = _resolve(a['path']);
  if (p == null) return ActionResult(false, _badPath);
  final ext = p.toLowerCase().split('.').last;
  if (!await File(p).exists()) return ActionResult(false, 'No existe el archivo');
  if ((await File(p).length()) > 40 * 1024 * 1024) return ActionResult(false, 'Archivo demasiado grande (máx. 40 MB)');
  String text;
  if (ext == 'docx') {
    text = await _ps('''
Add-Type -AssemblyName System.IO.Compression.FileSystem
\$z = [IO.Compression.ZipFile]::OpenRead(${_q(p)})
try { \$e = \$z.GetEntry('word/document.xml'); \$r = New-Object IO.StreamReader(\$e.Open()); \$x = \$r.ReadToEnd(); \$r.Close() } finally { \$z.Dispose() }
(\$x -replace '</w:p>', "`n" -replace '<[^>]+>', '') -replace '&amp;','&' -replace '&lt;','<' -replace '&gt;','>' ''');
  } else if (ext == 'pdf') {
    final pages = (int.tryParse('${a['pages'] ?? 10}') ?? 10).clamp(1, 30);
    text = await _ps(_pdfOcrPs.replaceAll('@PATH@', _q(p)).replaceAll('@MAX@', '$pages'));
  } else {
    return ActionResult(false, 'Solo .docx y .pdf (para texto plano usa read_file)');
  }
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (text.isEmpty) return ActionResult(false, 'No se pudo extraer texto del documento');
  final cut = text.length > 20000;
  return ActionResult(true, 'Documento leído (${text.length} caracteres${cut ? ', recortado' : ''})',
      {'content': cut ? text.substring(0, 20000) : text, 'truncated': cut, 'warning': _dataWarn});
}

/// PDF → imágenes (Windows.Data.Pdf) → texto (Windows.Media.Ocr). Todo integrado en Windows 10, sin instalar nada.
const _pdfOcrPs = r'''
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) { $task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); $task.Wait(-1) | Out-Null; $task.Result }
function AwaitA($op) { $m = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' })[0]; $m.Invoke($null, @($op)).Wait(-1) | Out-Null }
[void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
[void][Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
[void][Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
[void][Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$f = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync(@PATH@)) ([Windows.Storage.StorageFile])
$doc = Await ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($f)) ([Windows.Data.Pdf.PdfDocument])
$ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
$sb = New-Object System.Text.StringBuilder
$n = [Math]::Min($doc.PageCount, @MAX@)
for ($i = 0; $i -lt $n; $i++) {
  $pg = $doc.GetPage($i)
  $ms = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
  AwaitA ($pg.RenderToStreamAsync($ms))
  $dec = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($ms)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $bmp = Await ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $res = Await ($ocr.RecognizeAsync($bmp)) ([Windows.Media.Ocr.OcrResult])
  [void]$sb.AppendLine("--- Página $($i+1) ---")
  foreach ($l in $res.Lines) { [void]$sb.AppendLine($l.Text) }
  $pg.Dispose()
}
$sb.ToString()
''';

Future<ActionResult> _reminder(Map<String, dynamic> a) async {
  final t = '${a['text'] ?? ''}'.trim();
  if (t.isEmpty || t.length > 300) return ActionResult(false, 'Recordatorio vacío o demasiado largo');
  Duration? d;
  final mins = num.tryParse('${a['minutes'] ?? ''}');
  if (mins != null) {
    if (mins <= 0 || mins > 7 * 24 * 60) return ActionResult(false, 'Minutos no válidos');
    d = Duration(seconds: (mins * 60).round());
  } else {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${a['time'] ?? ''}'.trim());
    if (m == null || int.parse(m[1]!) > 23 || int.parse(m[2]!) > 59) return ActionResult(false, 'Indica una hora HH:MM o los minutos');
    final now = DateTime.now();
    var at = DateTime(now.year, now.month, now.day, int.parse(m[1]!), int.parse(m[2]!));
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    d = at.difference(now);
  }
  Hub.instance.addTimer('Recordatorio: ${_short(t)}', d, done: '🔔 Recordatorio: $t');
  final at = DateTime.now().add(d);
  return ActionResult(true, 'Te aviso a las ${_two(at.hour)}:${_two(at.minute)}: ${_short(t)}');
}

Future<ActionResult> _notifyWhen(Map<String, dynamic> a) async {
  final c = '${a['condition']}', target = '${a['target'] ?? ''}'.trim();
  final msg = '${a['message'] ?? ''}'.trim();
  final then = '${a['then'] ?? ''}'.trim();
  if (then.length > 500) return ActionResult(false, 'Orden encadenada demasiado larga');
  switch (c) {
    case 'process_exit':
      final n = target.toLowerCase().replaceAll(RegExp(r'\.exe$'), '');
      if (!RegExp(r'^[a-z0-9 ._\-]{1,60}$').hasMatch(n)) return ActionResult(false, 'Proceso no válido');
      Hub.instance.watch(msg.isEmpty ? '$n se ha cerrado' : msg, () async {
        final r = await Process.run('tasklist', ['/FI', 'IMAGENAME eq $n.exe', '/NH']);
        return !'${r.stdout}'.toLowerCase().contains('$n.exe');
      }, then: then);
    case 'downloads_done':
      var calm = 0;
      Hub.instance.watch(msg.isEmpty ? 'La descarga parece terminada (la red está en reposo)' : msg, () async {
        final out = await _ps(r"(Get-Counter '\Network Interface(*)\Bytes Received/sec' -SampleInterval 2 -MaxSamples 1).CounterSamples | Measure-Object -Property CookedValue -Sum | ForEach-Object { [int]$_.Sum }");
        final bps = int.tryParse(out.trim()) ?? 0;
        calm = bps < 150 * 1024 ? calm + 1 : 0;
        return calm >= 4; // ~2 minutos por debajo de 150 KB/s
      }, every: const Duration(seconds: 30), then: then);
    case 'cpu_idle':
      var calm = 0;
      Hub.instance.watch(msg.isEmpty ? 'El PC ya está desocupado (CPU en reposo)' : msg, () async {
        final out = await _ps(r'(Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average');
        calm = (num.tryParse(out.trim()) ?? 100) < 15 ? calm + 1 : 0;
        return calm >= 3;
      }, every: const Duration(seconds: 30), then: then);
    case 'file_exists':
      final p = _resolve(target);
      if (p == null) return ActionResult(false, _badPath);
      Hub.instance.watch(msg.isEmpty ? 'Ya existe ${p.split('\\').last}' : msg, () => File(p).exists(), then: then);
    default:
      return ActionResult(false, 'Condición no válida');
  }
  return ActionResult(true, then.isEmpty ? 'Te avisaré en el móvil cuando ocurra (máx. 6 h)' : 'Cuando ocurra te aviso y haré: ${_short(then)}');
}

/// Busca la ventana de petición de AnyDesk y pulsa «Aceptar» con UI Automation.
const _anydeskAcceptPs = r'''
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$root = [Windows.Automation.AutomationElement]::RootElement
$cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
foreach ($w in $root.FindAll([Windows.Automation.TreeScope]::Children, [Windows.Automation.Condition]::TrueCondition)) {
  try { $pid2 = $w.Current.ProcessId; $pn = (Get-Process -Id $pid2 -ErrorAction SilentlyContinue).ProcessName } catch { continue }
  if ($pn -notmatch '^anydesk') { continue }
  foreach ($b in $w.FindAll([Windows.Automation.TreeScope]::Descendants, $cond)) {
    if ($b.Current.Name -match '^(Aceptar|Accept)$') {
      $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); 'OK'; exit
    }
  }
}
'NO'
''';

Future<ActionResult> _anydesk(Map<String, dynamic> a) async {
  if (!HostSettings.instance.get<bool>('anydesk')) {
    return ActionResult(false, 'AnyDesk desde el móvil está desactivado (Ajustes > Seguridad en el PC)');
  }
  final cands = [
    r'C:\Program Files (x86)\AnyDesk\AnyDesk.exe',
    r'C:\Program Files\AnyDesk\AnyDesk.exe',
    '${Platform.environment['USERPROFILE']}\\Downloads\\AnyDesk.exe',
    '${Platform.environment['USERPROFILE']}\\Desktop\\AnyDesk.exe',
  ];
  String? exe;
  for (final c in cands) {
    if (await File(c).exists()) {
      exe = c;
      break;
    }
  }
  if (exe == null) return ActionResult(false, 'AnyDesk no está instalado. Descárgalo gratis de anydesk.com e instálalo en el PC.');
  await Process.start(exe, const [], mode: ProcessStartMode.detached);
  String id = '';
  try {
    final r = await Process.run(exe, ['--get-id']).timeout(const Duration(seconds: 8));
    id = '${r.stdout}'.trim();
  } catch (_) {}
  // Acepta la primera petición entrante durante 90 s y se detiene.
  var tries = 0;
  Timer.periodic(const Duration(seconds: 2), (t) async {
    if (++tries > 45) {
      t.cancel();
      return;
    }
    try {
      if ((await _ps(_anydeskAcceptPs)).trim() == 'OK') {
        t.cancel();
        Hub.instance.notify('AnyDesk: conexión aceptada');
      }
    } catch (_) {}
  });
  return ActionResult(true, id.isEmpty ? 'AnyDesk abierto. Conéctate ahora desde el móvil (90 s)' : 'AnyDesk abierto. ID: $id · conéctate desde el móvil en los próximos 90 s',
      {'anydesk_id': id});
}

// ─────────────── Spotify (API oficial, gratis) ───────────────

final _spotifyActs = <_Act>[
  _Act('spotify_play', 'Busca y reproduce en Spotify una canción, artista, álbum o lista (también por estado de ánimo: «música tranquila para estudiar» → type playlist con una búsqueda adecuada).', _spPlay,
      props: {
        'query': {'type': 'string', 'description': 'Qué buscar'},
        'type': {'type': 'string', 'enum': ['track', 'artist', 'album', 'playlist']},
      },
      required: ['query']),
  _Act('spotify_control', 'Controla Spotify: pause, resume, next, previous.', _spControl,
      props: {'action': {'type': 'string', 'enum': ['pause', 'resume', 'next', 'previous']}}, required: ['action']),
  _Act('spotify_now', 'Qué está sonando ahora en Spotify.', _spNow),
];

Future<ActionResult?> _spReady() async {
  if (!await Spotify.instance.connected) {
    return ActionResult(false, 'Spotify no está conectado a Kairo (Ajustes › Spotify). Mientras, puedo usar la pantalla o las teclas multimedia.');
  }
  return null;
}

Future<ActionResult> _spPlay(Map<String, dynamic> a) async {
  final nr = await _spReady();
  if (nr != null) return nr;
  final q = '${a['query'] ?? ''}'.trim();
  final type = const {'track', 'artist', 'album', 'playlist'}.contains(a['type']) ? '${a['type']}' : 'track';
  if (q.isEmpty || q.length > 200) return ActionResult(false, 'Búsqueda vacía');
  final (code, j) = await Spotify.instance.api('GET', '/search', query: {'q': q, 'type': type, 'limit': '5'});
  if (code != 200 || j is! Map) return ActionResult(false, 'Spotify no respondió a la búsqueda ($code)');
  final items = ((j['${type}s'] as Map?)?['items'] as List? ?? const []).whereType<Map>().toList();
  if (items.isEmpty) return ActionResult(false, 'Sin resultados en Spotify para "$q"');
  final it = items.first;
  final uri = '${it['uri']}', name = '${it['name']}';
  final who = type == 'track' ? ' — ${((it['artists'] as List?)?.firstOrNull as Map?)?['name'] ?? ''}' : '';
  final body = type == 'track' ? {'uris': [uri]} : {'context_uri': uri};
  final (pc, pj) = await Spotify.instance.api('PUT', '/me/player/play', body: body);
  if (pc == 204 || pc == 200) {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final (_, now) = await Spotify.instance.api('GET', '/me/player/currently-playing');
    final playing = now is Map && now['is_playing'] == true;
    return ActionResult(true, '${playing ? 'Sonando' : 'Enviado a Spotify'}: $name$who${playing ? ' (comprobado)' : ''}');
  }
  // Sin Premium (403) o sin dispositivo activo (404): se abre en la app de Spotify del PC.
  if (Platform.isWindows) {
    await Process.run('explorer.exe', [uri]);
  } else {
    await _openWith(uri);
  }
  final why = pc == 403 ? 'tu cuenta no es Premium' : pc == 404 ? 'no había un reproductor activo' : 'error $pc';
  return ActionResult(true, 'Abierto en Spotify: $name$who ($why: pulsa reproducir si no empieza solo)', {'api_error': pj is Map ? pj['error'] : null});
}

Future<ActionResult> _spControl(Map<String, dynamic> a) async {
  final act = '${a['action']}';
  final (m, path) = switch (act) {
    'pause' => ('PUT', '/me/player/pause'),
    'resume' => ('PUT', '/me/player/play'),
    'next' => ('POST', '/me/player/next'),
    'previous' => ('POST', '/me/player/previous'),
    _ => ('', ''),
  };
  if (m.isEmpty) return ActionResult(false, 'Acción no válida');
  if (await Spotify.instance.connected) {
    final (c, _) = await Spotify.instance.api(m, path);
    if (c == 204 || c == 200) return ActionResult(true, 'Spotify: $act');
  }
  // Alternativa sin Premium: teclas multimedia del sistema.
  return _media({'action': act == 'next' ? 'next' : act == 'previous' ? 'previous' : 'play_pause'});
}

Future<ActionResult> _spNow(Map<String, dynamic> a) async {
  final nr = await _spReady();
  if (nr != null) return nr;
  final (c, j) = await Spotify.instance.api('GET', '/me/player/currently-playing');
  if (c == 204 || j is! Map || j['item'] == null) return ActionResult(true, 'No suena nada en Spotify ahora');
  final it = j['item'] as Map;
  final artist = ((it['artists'] as List?)?.firstOrNull as Map?)?['name'] ?? '';
  return ActionResult(true, '${j['is_playing'] == true ? 'Sonando' : 'En pausa'}: ${it['name']} — $artist');
}


Future<ActionResult> _listening(Map<String, dynamic> a) async {
  final h = (_int(a['hours']) ?? 24).clamp(1, 720);
  final q = '${a['search'] ?? ''}'.trim().toLowerCase();
  final since = DateTime.now().subtract(Duration(hours: h)).millisecondsSinceEpoch;
  final f = File('$kairoDataDir${_sep}listening.jsonl');
  if (!await f.exists()) return ActionResult(true, 'Todavía no hay historial de música', {'songs': []});
  final out = <Map<String, Object?>>[];
  for (final l in await f.readAsLines()) {
    try {
      final j = jsonDecode(l) as Map;
      final ts = (j['ts'] as num).toInt();
      if (ts < since) continue;
      if (q.isNotEmpty && !'${j['title']} ${j['artist']}'.toLowerCase().contains(q)) continue;
      final d = DateTime.fromMillisecondsSinceEpoch(ts);
      out.add({
        'when': '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
        'title': j['title'], 'artist': j['artist'], 'app': j['app'],
      });
    } catch (_) {}
  }
  final last = out.length > 80 ? out.sublist(out.length - 80) : out;
  return ActionResult(true, out.isEmpty ? 'No sonó nada en ese tiempo' : '${out.length} canciones en las últimas $h h', {'songs': last});
}
