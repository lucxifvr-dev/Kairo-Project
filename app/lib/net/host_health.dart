part of 'host.dart';

// ───────────── Comprobador real de Tailscale y móviles (1.2) ─────────────
// Antes el estado se decidía una sola vez al arrancar y el número de móviles se calculaba restando 1 a las
// conexiones: daba falsos positivos. Ahora, cada 30 s:
//  · se pregunta a Tailscale de verdad (`tailscale status --json`): ¿instalado?, ¿en marcha?, ¿con conexión?,
//  · se cuentan solo los móviles autenticados con conexión viva (el ping de 15 s cierra las conexiones muertas),
//  · se miran los móviles de tu red Tailscale (en línea o última vez visto),
//  · si Tailscale aparece después de arrancar Kairo, se abre también el puerto en Tailscale sin reiniciar.

/// Estado para la interfaz: ts = ok | stopped | offline | missing | unknown.
final hostHealth = ValueNotifier<Map<String, Object?>>({'ts': 'unknown', 'phones': <Map<String, Object?>>[], 'tsPhones': <Map<String, Object?>>[]});

String? _tsExe() {
  if (Platform.isWindows) {
    for (final p in [
      '${Platform.environment['ProgramFiles'] ?? r'C:\Program Files'}\\Tailscale\\tailscale.exe',
      '${Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)'}\\Tailscale\\tailscale.exe',
    ]) {
      if (File(p).existsSync()) return p;
    }
    return null;
  }
  for (final p in ['/usr/bin/tailscale', '/usr/local/bin/tailscale', '/opt/homebrew/bin/tailscale', '/Applications/Tailscale.app/Contents/MacOS/Tailscale']) {
    if (File(p).existsSync()) return p;
  }
  return null;
}

/// «hace 5 min», «hace 3 h», «hace 2 días».
String agoText(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 48) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} días';
}

extension _Health on HostServer {
  void _startHealth() {
    unawaited(_checkHealth());
    // Cada 30 s si hay algún problema; si todo va bien, cada 2 minutos (cada consulta abre el programa de Tailscale).
    var n = 0;
    Timer.periodic(const Duration(seconds: 30), (_) {
      if (hostHealth.value['ts'] == 'ok' && hostHealth.value['bound'] == true && ++n % 4 != 0) return;
      unawaited(_checkHealth());
    });
  }

  Future<void> _checkHealth() async {
    var ts = 'unknown';
    var tsText = '';
    String? ip;
    final tsPhones = <Map<String, Object?>>[];
    final exe = _tsExe();
    if (exe == null) {
      ts = 'missing';
      tsText = 'Tailscale no está instalado';
    } else {
      try {
        final r = await Process.run(exe, ['status', '--json'], stdoutEncoding: utf8).timeout(const Duration(seconds: 10));
        final j = jsonDecode('${r.stdout}') as Map;
        final state = '${j['BackendState']}';
        final self = (j['Self'] as Map?) ?? const {};
        final ips = (j['TailscaleIPs'] as List?) ?? const [];
        ip = ips.map((e) => '$e').where((e) => e.contains('.')).firstOrNull;
        if (state != 'Running') {
          ts = 'stopped';
          tsText = switch (state) {
            'NeedsLogin' => 'Tailscale necesita que inicies sesión',
            'Stopped' => 'Tailscale está desconectado (pulsa Connect)',
            'Starting' => 'Tailscale está arrancando…',
            _ => 'Tailscale no está en marcha ($state)',
          };
        } else if (self['Online'] != true) {
          ts = 'offline';
          tsText = 'Tailscale en marcha pero sin conexión (¿sin internet?)';
        } else {
          ts = 'ok';
          tsText = 'Tailscale conectado';
        }
        for (final p in ((j['Peer'] as Map?) ?? const {}).values) {
          final m = p as Map;
          final os = '${m['OS']}'.toLowerCase();
          if (os != 'android' && os != 'ios') continue;
          final seen = DateTime.tryParse('${m['LastSeen']}');
          tsPhones.add({
            'name': '${m['HostName']}',
            'online': m['Online'] == true,
            'seen': m['Online'] == true ? 'en línea' : (seen == null || seen.year < 2000 ? 'nunca visto' : 'visto ${agoText(seen.toLocal())}'),
          });
        }
      } catch (_) {
        ts = 'unknown';
        tsText = 'No se pudo consultar a Tailscale';
      }
    }

    // ¿Kairo escucha de verdad en Tailscale? Si Tailscale apareció después de arrancar, se abre el puerto ahora.
    var bound = _addr != null && !_addr!.isLoopback;
    if (!bound && ts == 'ok' && _srv != null) {
      final a = await HostServer.tailscaleAddress();
      if (a != null) {
        try {
          final s = await HttpServer.bind(a, _port);
          s.listen(_onRequest, onError: (Object e) => _log('Error del servidor: ${e.runtimeType}'));
          _srvLocal ??= _srv; // el que había (127.0.0.1) queda como canal local
          _srv = s;
          _addr = a;
          bound = true;
          bindInfo.value = '${a.address}:$_port (Tailscale)';
          _log('Tailscale apareció: ahora también escucho en ${bindInfo.value}');
        } catch (e) {
          _log('No se pudo abrir el puerto en Tailscale: ${e.runtimeType}');
        }
      }
    }
    if (bound && ts != 'ok' && ts != 'unknown') {
      bindInfo.value = '${_addr!.address}:$_port (Tailscale sin conexión)';
    } else if (bound && ts == 'ok' && !bindInfo.value.contains('(Tailscale)')) {
      bindInfo.value = '${_addr!.address}:$_port (Tailscale)';
    }

    // Móviles: solo los autenticados con conexión viva (la interfaz de esta PC no cuenta).
    final phones = <Map<String, Object?>>[
      for (final d in _auth.values)
        if (d.id != _localId) {'name': d.name},
    ];
    final paired = store.devices.value.where((d) => !d.revoked && d.id != _localId && d.name != 'Esta PC').toList();
    hostHealth.value = {
      'ts': ts,
      'tsText': tsText,
      'ip': ip,
      'bound': bound,
      'phones': phones,
      'paired': [
        for (final d in paired)
          {
            'name': d.name,
            'connected': phones.any((p) => p['name'] == d.name),
            'seen': d.lastSeen == null ? 'nunca' : agoText(DateTime.fromMillisecondsSinceEpoch(d.lastSeen!)),
            if (phoneStatus[d.name]?['battery'] != null)
              'battery': '${phoneStatus[d.name]!['battery']} %${phoneStatus[d.name]!['charging'] == true ? ' ⚡' : ''}',
          },
      ],
      'tsPhones': tsPhones,
      'checked': DateTime.now().millisecondsSinceEpoch,
    };
  }
}
