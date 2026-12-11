part of 'actions.dart';

// ───────────── Sistema y hogar (1.2, tanda 6) ─────────────
// Volumen por programa, micrófono predeterminado, GPU y temperaturas, historial de velocidad, Bluetooth y resolución.
// Todo con APIs de Windows (Core Audio, contadores de rendimiento, WinRT), sin instalar nada.

const _mixCs = r'''
using System; using System.Runtime.InteropServices; using System.Collections.Generic; using System.Diagnostics;
[StructLayout(LayoutKind.Sequential)] public struct MKey { public Guid g; public int p; }
[StructLayout(LayoutKind.Sequential)] public struct MVar { public ushort vt; public ushort r1, r2, r3; public IntPtr p; public IntPtr p2; }
[Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMProps { int Count(out int c); int At(int i, out MKey k); int Get(ref MKey k, out MVar v); }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMDev { int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); int Open(int a, out IMProps s); int Id([MarshalAs(UnmanagedType.LPWStr)] out string id); }
[Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMCol { int Count(out int c); int Item(int i, out IMDev d); }
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMEnum { int Enum(int flow, int mask, out IMCol c); int Def(int flow, int role, out IMDev d); }
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMEnum2 {}
[Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMPolicy { int a(); int b(); int c(); int d(); int e(); int f(); int g(); int h(); int i(); int j(); int SetDef([MarshalAs(UnmanagedType.LPWStr)] string id, int role); }
[ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class MPolicyClient {}
[Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessMgr2 { int a(); int b(); int GetSessionEnumerator(out ISessEnum e); }
[Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessEnum { int GetCount(out int c); int GetSession(int i, out ISessCtl2 s); }
[Guid("bfb7ff88-7239-4fc9-8fa2-07c950be9c6d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessCtl2 { int s1(); int s2(); int s3(); int s4(); int s5(); int s6(); int s7(); int s8(); int s9(); int s10(); int s11(); int GetProcessId(out uint pid); }
[Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISimpleVol { int SetMasterVolume(float v, ref Guid g); int GetMasterVolume(out float v); int SetMute(bool m, ref Guid g); int GetMute(out bool m); }
public static class KMix {
  static IMEnum E() { return (IMEnum)new MMEnum2(); }
  // Dispositivos de captura (micrófonos): id|nombre|predeterminado
  public static List<string> Mics() {
    var e = E(); IMCol c; e.Enum(1, 1, out c); int n; c.Count(out n);
    IMDev d0; string def = ""; if (e.Def(1, 1, out d0) == 0) d0.Id(out def);
    var r = new List<string>();
    for (int i = 0; i < n; i++) { IMDev d; c.Item(i, out d); string id; d.Id(out id); IMProps s; d.Open(0, out s);
      var k = new MKey { g = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), p = 14 }; MVar v; s.Get(ref k, out v);
      r.Add(id + "|" + Marshal.PtrToStringUni(v.p) + "|" + (id == def ? "1" : "0")); }
    return r;
  }
  public static void SetMic(string id) { var p = (IMPolicy)new MPolicyClient(); for (int r = 0; r < 3; r++) p.SetDef(id, r); }
  // Sesiones de audio de la salida predeterminada: programa|volumen|silenciado
  static List<KeyValuePair<string, ISimpleVol>> Sessions() {
    var e = E(); IMDev d; e.Def(0, 1, out d);
    var iid = typeof(ISessMgr2).GUID; object o; d.Activate(ref iid, 23, IntPtr.Zero, out o);
    ISessEnum se; ((ISessMgr2)o).GetSessionEnumerator(out se); int n; se.GetCount(out n);
    var r = new List<KeyValuePair<string, ISimpleVol>>();
    for (int i = 0; i < n; i++) { ISessCtl2 s; se.GetSession(i, out s); uint pid; s.GetProcessId(out pid); if (pid == 0) continue;
      string name; try { name = Process.GetProcessById((int)pid).ProcessName; } catch { continue; }
      r.Add(new KeyValuePair<string, ISimpleVol>(name, (ISimpleVol)s)); }
    return r;
  }
  public static List<string> Apps() {
    var r = new List<string>();
    foreach (var kv in Sessions()) { float v; bool m; kv.Value.GetMasterVolume(out v); kv.Value.GetMute(out m); r.Add(kv.Key + "|" + Math.Round(v * 100) + "|" + (m ? "1" : "0")); }
    return r;
  }
  public static int SetApp(string app, float vol, int mute) {
    int n = 0; var g = Guid.Empty;
    foreach (var kv in Sessions()) { if (kv.Key.IndexOf(app, StringComparison.OrdinalIgnoreCase) < 0) continue;
      if (vol >= 0) kv.Value.SetMasterVolume(vol, ref g); if (mute >= 0) kv.Value.SetMute(mute == 1, ref g); n++; }
    return n;
  }
}
''';

String _mix(String call) => "Add-Type -TypeDefinition @'\n$_mixCs\n'@\n$call";

final _sysActs = <_Act>[
  _Act('list_app_volumes', 'Volumen de cada programa que está sonando (mezclador de volumen de Windows).', (a) async {
    final out = await _ps(_mix(r'[KMix]::Apps() | ForEach-Object { $_ }'));
    final l = [
      for (final x in out.split('\n').map((e) => e.trim()).where((e) => e.contains('|')))
        {'app': x.split('|')[0], 'volume': int.tryParse(x.split('|')[1]) ?? 0, 'muted': x.split('|')[2] == '1'},
    ];
    final seen = <String>{};
    final u = [for (final x in l) if (seen.add('${x['app']}')) x];
    return ActionResult(true, u.isEmpty ? 'Ningún programa tiene audio abierto' : u.map((x) => '${x['app']} ${x['volume']} %${x['muted'] == true ? ' (silenciado)' : ''}').join(' · '), {'apps': u});
  }),
  _Act('set_app_volume', 'Cambia el volumen de UN programa (p. ej. bajar solo Discord) o lo silencia, sin tocar el volumen general.', (a) async {
    final app = '${a['app'] ?? ''}'.trim();
    if (!RegExp(r'^[\w .\-]{2,40}$').hasMatch(app)) return ActionResult(false, 'Nombre de programa no válido');
    final p = _int(a['percent']);
    final mute = a['mute'] == null ? -1 : (a['mute'] == true ? 1 : 0);
    if (p == null && mute < 0) return ActionResult(false, 'Indica percent o mute');
    if (p != null && (p < 0 || p > 100)) return ActionResult(false, 'Volumen 0-100');
    final n = int.tryParse(await _ps(_mix('[KMix]::SetApp(${_q(app)}, ${p == null ? -1 : p / 100}, $mute)'))) ?? 0;
    if (n == 0) return ActionResult(false, '«$app» no tiene audio abierto ahora (mira list_app_volumes)');
    return ActionResult(true, '$app: ${p != null ? 'volumen $p %' : ''}${mute >= 0 ? (mute == 1 ? ' silenciado' : ' con sonido') : ''}'.trim());
  }, props: {'app': {'type': 'string'}, 'percent': {'type': 'integer'}, 'mute': {'type': 'boolean'}}, required: ['app']),
  _Act('list_microphones', 'Micrófonos disponibles y cuál es el predeterminado.', (a) async {
    final l = await _mics();
    return ActionResult(true, l.isEmpty ? 'No hay micrófonos activos' : l.map((x) => '${x[2] == '1' ? '● ' : ''}${x[1]}').join(' · '),
        {'microphones': [for (final x in l) {'name': x[1], 'default': x[2] == '1'}]});
  }),
  _Act('set_microphone', 'Cambia el micrófono predeterminado por su nombre (o parte).', (a) async {
    final q = '${a['name'] ?? ''}'.trim().toLowerCase();
    if (q.isEmpty || q.length > 80) return ActionResult(false, 'Nombre no válido');
    final l = await _mics();
    final m = l.where((x) => x[1].toLowerCase().contains(q)).toList();
    if (m.isEmpty) return ActionResult(false, 'No encuentro un micrófono con «$q». Hay: ${l.map((x) => x[1]).join(', ')}');
    if (m.length > 1) return ActionResult(false, 'Varios coinciden: ${m.map((x) => x[1]).join(', ')}');
    if (!RegExp(r'^\{[0-9a-fA-F.\-}{]+$').hasMatch(m.first[0])) return ActionResult(false, 'Identificador inesperado');
    await _ps(_mix('[KMix]::SetMic(${_q(m.first[0])})'));
    final ok = (await _mics()).any((x) => x[0] == m.first[0] && x[2] == '1');
    return ActionResult(ok, ok ? 'Micrófono: ${m.first[1]} (comprobado)' : 'No se pudo cambiar el micrófono');
  }, props: {'name': {'type': 'string'}}, required: ['name']),
  _Act('gpu_status', 'Uso de la tarjeta gráfica (GPU) y su memoria, y temperaturas si el equipo las da.', _gpu),
  _Act('speed_history', 'Historial de las mediciones de velocidad de internet (speed_test) para ver si va peor que otros días.', (a) async {
    final f = File('$kairoDataDir${_sep}speed.jsonl');
    if (!f.existsSync()) return ActionResult(true, 'Aún no hay mediciones: pide «mide mi internet»');
    final l = [for (final x in f.readAsLinesSync().where((e) => e.trim().isNotEmpty)) jsonDecode(x) as Map];
    final last = l.length > 30 ? l.sublist(l.length - 30) : l;
    final avg = last.map((e) => (e['down'] as num).toDouble()).reduce((x, y) => x + y) / last.length;
    return ActionResult(true, '${last.length} mediciones · media ${avg.toStringAsFixed(1)} Mbps · última ${last.last['down']} Mbps', {
      'history': [for (final e in last) '${DateTime.fromMillisecondsSinceEpoch((e['ts'] as num).toInt()).toString().substring(0, 16)} · ${e['down']} Mbps · ${e['ping']} ms'],
    });
  }),
  _Act('bluetooth', 'Bluetooth: estado y dispositivos emparejados; con on=true/false lo enciende o lo apaga.', _bluetooth,
      props: {'on': {'type': 'boolean'}}),
  _Act('display_info', 'Pantallas conectadas con su resolución y frecuencia, y las resoluciones posibles de la principal.', (a) async {
    final out = await _ps(_dispCs('[KDisp]::Info()'));
    return ActionResult(true, out.split('\n').first, {'info': out.split('\n').where((e) => e.trim().isNotEmpty).toList()});
  }),
  _Act('set_resolution', 'Cambia la resolución de la pantalla principal (p. ej. 1920x1080). Windows la prueba antes de aplicarla.', (a) async {
    final w = _int(a['width']), h = _int(a['height']);
    if (w == null || h == null || w < 640 || h < 480 || w > 7680 || h > 4320) return ActionResult(false, 'Resolución no válida');
    final r = (await _ps(_dispCs('[KDisp]::Set($w, $h)'))).trim();
    return ActionResult(r == '0', r == '0' ? 'Resolución: ${w}x$h' : 'Esa resolución no la admite la pantalla (código $r)');
  }, props: {'width': {'type': 'integer'}, 'height': {'type': 'integer'}}, required: ['width', 'height'], risk: Risk.confirm,
      describe: (a) => 'Cambiar la resolución a ${a['width']}x${a['height']}'),
];

Future<List<List<String>>> _mics() async {
  final out = await _ps(_mix(r'[KMix]::Mics() | ForEach-Object { $_ }'));
  return [for (final l in out.split('\n').map((e) => e.trim()).where((e) => e.contains('|'))) l.split('|')];
}

Future<ActionResult> _gpu(Map<String, dynamic> a) async {
  final out = await _ps(r'''
$name = (Get-CimInstance Win32_VideoController | Select-Object -First 1).Name
$u = (Get-Counter '\GPU Engine(*engtype_3D)\Utilization Percentage' -ErrorAction SilentlyContinue).CounterSamples | Measure-Object CookedValue -Sum
$m = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction SilentlyContinue).CounterSamples | Measure-Object CookedValue -Sum
$s = (Get-Counter '\GPU Adapter Memory(*)\Shared Usage' -ErrorAction SilentlyContinue).CounterSamples | Measure-Object CookedValue -Sum
$t = $null
try { $t = (Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop | Select-Object -First 1).CurrentTemperature } catch {}
$nv = $null
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) { $nv = (nvidia-smi --query-gpu=temperature.gpu,utilization.gpu --format=csv,noheader,nounits) -join ';' }
[pscustomobject]@{ name=$name; use=[math]::Round([math]::Min(100,$u.Sum)); ded=[math]::Round($m.Sum/1MB); shr=[math]::Round($s.Sum/1MB); acpi=$t; nv=$nv } | ConvertTo-Json -Compress''');
  final j = jsonDecode(out) as Map;
  final acpi = j['acpi'] is num ? ((j['acpi'] as num) / 10 - 273.15).round() : null;
  final nv = '${j['nv'] ?? ''}'.split(',').map((e) => e.trim()).toList();
  final gpuT = nv.length >= 2 ? int.tryParse(nv[0]) : null;
  final temps = [if (gpuT != null) 'GPU $gpuT °C', if (acpi != null) 'placa $acpi °C'];
  return ActionResult(true,
      '${j['name']}: ${j['use']} % de uso · memoria ${j['ded']} MB dedicada + ${j['shr']} MB compartida${temps.isEmpty ? '' : ' · ${temps.join(', ')}'}',
      {
        'gpu': j['name'], 'use_percent': j['use'], 'dedicated_mb': j['ded'], 'shared_mb': j['shr'],
        'temperatures': temps.isEmpty ? 'Este equipo no da temperaturas sin permisos de administrador (Windows las oculta).' : temps,
      });
}

Future<ActionResult> _bluetooth(Map<String, dynamic> a) async {
  final on = a['on'];
  final set = on is bool ? (on ? 'On' : 'Off') : '';
  final out = await _ps('''
Add-Type -AssemblyName System.Runtime.WindowsRuntime
\$as = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { \$_.Name -eq 'AsTask' -and \$_.GetParameters().Count -eq 1 -and \$_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function W(\$op, [Type]\$t) { \$x = \$as.MakeGenericMethod(\$t).Invoke(\$null, @(\$op)); \$x.Wait(-1) | Out-Null; \$x.Result }
[void][Windows.Devices.Radios.Radio, Windows.System.Devices, ContentType = WindowsRuntime]
\$radios = W ([Windows.Devices.Radios.Radio]::GetRadiosAsync()) ([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]])
\$bt = \$radios | Where-Object { \$_.Kind -eq 'Bluetooth' } | Select-Object -First 1
if (-not \$bt) { 'none'; exit 0 }
${set.isEmpty ? '' : '[void](W (\$bt.SetStateAsync([Windows.Devices.Radios.RadioState]::$set)) ([Windows.Devices.Radios.RadioAccessStatus])); Start-Sleep -Milliseconds 800'}
"state=\$(\$bt.State)"
try { Get-PnpDevice -Class Bluetooth -ErrorAction Stop | Where-Object { \$_.FriendlyName -and \$_.InstanceId -like 'BTHENUM*' -or \$_.InstanceId -like 'BTHLE\\DEV*' } | Select-Object -ExpandProperty FriendlyName -Unique } catch {}
''');
  if (out.trim() == 'none') return ActionResult(false, 'Este equipo no tiene Bluetooth');
  final lines = out.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  final st = lines.firstWhere((e) => e.startsWith('state='), orElse: () => 'state=?').substring(6);
  final devs = lines.where((e) => !e.startsWith('state=')).toSet().take(20).toList();
  final txt = st == 'On' ? 'encendido' : st == 'Off' ? 'apagado' : st;
  return ActionResult(true, 'Bluetooth $txt${devs.isEmpty ? '' : ' · emparejados: ${devs.take(6).join(', ')}'}', {'state': txt, 'paired': devs});
}

String _dispCs(String call) => r"""Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Collections.Generic;
[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct DM { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string n; public short v1, v2, size, extra; public int fields;
  public int x, y, orient, fixedOut; public short color, duplex, yres, tt, collate; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string form;
  public short lp; public int bpp, w, h, flags, freq, icm1, icm2, media, dither, r1, r2, pw, ph; }
public static class KDisp {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettings(string d, int i, ref DM m);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettings(ref DM m, int f);
  public static string Info() {
    var m = new DM(); m.size = (short)Marshal.SizeOf(m); EnumDisplaySettings(null, -1, ref m);
    var s = new SortedSet<string>(); var k = new DM(); k.size = (short)Marshal.SizeOf(k);
    for (int i = 0; EnumDisplaySettings(null, i, ref k); i++) if (k.w >= 800) s.Add(k.w + "x" + k.h);
    return "Pantalla principal: " + m.w + "x" + m.h + " a " + m.freq + " Hz\nPosibles: " + string.Join(", ", s);
  }
  public static int Set(int w, int h) {
    var m = new DM(); m.size = (short)Marshal.SizeOf(m); EnumDisplaySettings(null, -1, ref m);
    m.w = w; m.h = h; m.fields = 0x80000 | 0x100000;
    int t = ChangeDisplaySettings(ref m, 2); if (t != 0) return t;   // CDS_TEST: primero se prueba
    return ChangeDisplaySettings(ref m, 1);                          // CDS_UPDATEREGISTRY
  }
}
'@
""" "\n$call";


// ── Detalles para la interfaz ──

/// Datos del archivo o carpeta de una acción que pide permiso (para enseñarlo en la tarjeta).
Map<String, Object?> confirmDetails(String name, Map<String, dynamic> args) {
  if (!const {'delete_to_recycle', 'move_path', 'modify_file', 'zip_files', 'unzip_file'}.contains(name)) return const {};
  final p = _resolve(args['path'] ?? args['from']);
  if (p == null) return const {};
  try {
    final d = Directory(p);
    if (d.existsSync()) {
      final l = d.listSync(followLinks: false).take(200).toList();
      return {'items': [for (final e in l.take(6)) _fileItem(e)], 'more': l.length > 6 ? l.length - 6 : 0};
    }
    final f = File(p);
    if (f.existsSync()) return {'items': [_fileItem(f)], 'bytes': f.lengthSync()};
  } catch (_) {}
  return const {};
}

Map<String, Object?> _fileItem(FileSystemEntity e) {
  final s = e.statSync();
  return {'name': _baseName(e.path), 'ts': s.modified.millisecondsSinceEpoch, 'bytes': e is File ? s.size : null};
}

const _nightKey = r"HKCU:\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default$windows.data.bluelightreduction.bluelightreductionstate\windows.data.bluelightreduction.bluelightreductionstate";

/// Brillo actual (null si la pantalla no lo permite) y luz nocturna (null si no se puede leer).
Future<Map<String, Object?>> pcExtra() async {
  if (!Platform.isWindows) return const {};
  try {
    final out = await _ps(
        "\$b=(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue|Select-Object -First 1).CurrentBrightness; \"b=\$b\"\n"
        "\$d=(Get-ItemProperty -LiteralPath '$_nightKey' -ErrorAction SilentlyContinue).Data; if(\$d){\"n=\$(\$d[18] -eq 0x15)\"}");
    final b = RegExp(r'b=(\d+)').firstMatch(out)?[1], n = RegExp(r'n=(\w+)').firstMatch(out)?[1];
    return {'brightness': b == null ? null : int.parse(b), 'night': n == null ? null : n == 'True'};
  } catch (_) {
    return const {};
  }
}

/// Enciende o apaga la luz nocturna de Windows (el mismo dato que cambia su interruptor).
Future<void> setNightLight(bool on) async {
  if (!Platform.isWindows) return;
  await _ps("\$k='$_nightKey'\n\$d=(Get-ItemProperty -LiteralPath \$k -ErrorAction SilentlyContinue).Data\nif(-not \$d){exit}\n"
      "\$cur=(\$d[18] -eq 0x15)\nif(\$cur -eq \$${on ? 'true' : 'false'}){exit}\n"
      "\$l=[System.Collections.Generic.List[byte]]::new([byte[]]\$d)\n"
      "if(\$cur){\$l[18]=0x13; \$l.RemoveRange(23,2)}else{\$l[18]=0x15; \$l.InsertRange(23,[byte[]](0x10,0x00))}\n"
      "for(\$i=10;\$i -lt 15;\$i++){if(\$l[\$i] -ne 0xff){\$l[\$i]=\$l[\$i]+1;break}}\n"
      "Set-ItemProperty -LiteralPath \$k -Name Data -Value ([byte[]]\$l.ToArray()) -Type Binary");
}
