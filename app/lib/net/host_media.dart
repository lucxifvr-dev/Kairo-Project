part of 'host.dart';

// ───────────── Lo que suena ahora (1.2) ─────────────
// Un único PowerShell de fondo lee cada 3 s los controles multimedia de Windows (sirve para Spotify, YouTube en el
// navegador, el reproductor de Windows…). Así no se lanza un proceso por consulta. Si no está disponible, se usa el
// título de la ventana de Spotify. Cada canción nueva se apunta en listening.jsonl (historial, solo en esta PC).

const _mediaPs = r"""
[Console]::OutputEncoding=[Text.Encoding]::UTF8
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$as=([System.WindowsRuntimeSystemExtensions].GetMethods()|?{$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})[0]
function Wait-Op($op,$t){$task=$as.MakeGenericMethod($t).Invoke($null,@($op));[void]$task.Wait(3000);$task.Result}
[void][Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
$T=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
$PropT=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]
$mgr=Wait-Op ($T::RequestAsync()) $T
while($true){
  # Si Kairo se cierra (aunque sea a la fuerza), este proceso también.
  if(-not (Get-Process -Id @PID@ -ErrorAction SilentlyContinue)){exit}
  try{
    # Todas las sesiones: primero la que está sonando; si ninguna suena, la actual de Windows (en pausa).
    $best=$null; $cur=$mgr.GetCurrentSession()
    foreach($x in @($mgr.GetSessions())){
      if("$($x.GetPlaybackInfo().PlaybackStatus)" -eq 'Playing'){ $best=$x; break }
    }
    if(-not $best){ $best=$cur }
    if(-not $best){'{}'}else{
      $info=Wait-Op ($best.TryGetMediaPropertiesAsync()) $PropT
      $tl=$best.GetTimelineProperties()
      @{pos=[int]$tl.Position.TotalSeconds;dur=[int]$tl.EndTime.TotalSeconds;upd=$tl.LastUpdatedTime.ToUnixTimeMilliseconds();app=$best.SourceAppUserModelId;title=$info.Title;artist=$info.Artist;album=$info.AlbumTitle;status="$($best.GetPlaybackInfo().PlaybackStatus)"}|ConvertTo-Json -Compress
    }
  }catch{'{}'}
  [Console]::Out.Flush()
  if($best){Start-Sleep -Seconds 3}else{Start-Sleep -Seconds 5}
}
""";

Map<String, Object?> _media = {'running': false};
final _coverBusy = <String>{};
Process? _mediaProc;
String _lastSong = '';

/// Nombre legible de la app que reproduce.
String _appName(String id) {
  final l = id.toLowerCase();
  if (l.contains('spotify')) return 'Spotify';
  for (final b in ['chrome', 'msedge', 'brave', 'thorium', 'firefox', 'opera', 'vivaldi']) {
    if (l.contains(b)) return 'Navegador';
  }
  if (l.contains('zunemusic') || l.contains('mediaplayer')) return 'Reproductor';
  final base = id.split(RegExp(r'[\/!]')).last.replaceAll(RegExp(r'\.exe$', caseSensitive: false), '');
  return base.isEmpty ? 'Multimedia' : base;
}

extension _Media on HostServer {
  void _startMedia() {
    if (!Platform.isWindows) return;
    Future<void> run() async {
      try {
        // El guion va en la propia orden, no en un archivo: nadie puede cambiarlo en el disco antes de que se ejecute.
        final old = File('$kairoDir${Platform.pathSeparator}media.ps1');
        if (await old.exists()) await old.delete();
        final bytes = [for (final u in _mediaPs.replaceAll('@PID@', '$pid').codeUnits) ...[u & 255, u >> 8]];
        final p = await Process.start('powershell', ['-NoProfile', '-NonInteractive', '-EncodedCommand', base64Encode(bytes)]);
        _mediaProc = p;
        unawaited(p.stderr.drain<void>());
        await for (final line in p.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
          try {
            final j = jsonDecode(line.trim()) as Map;
            _onMedia(Map<String, dynamic>.from(j));
          } catch (_) {}
        }
      } catch (_) {}
      _mediaProc = null;
      // Si el proceso se cae, se vuelve a intentar al minuto.
      Timer(const Duration(minutes: 1), () => unawaited(run()));
    }

    unawaited(run());
  }

  void _onMedia(Map<String, dynamic> j) {
    final title = '${j['title'] ?? ''}'.trim();
    // Vídeos de webs sin título real (un identificador tipo «100221--2d79bd45-…»): no es música, no se muestra.
    final junk = !title.contains(' ') && title.length >= 16 && RegExp(r'\d').hasMatch(title) && RegExp(r'^[\w.\-]+$').hasMatch(title);
    if (title.isEmpty || junk) {
      _media = {'running': false};
      return;
    }
    final playing = j['status'] == 'Playing';
    final artist = '${j['artist'] ?? ''}'.trim();
    _media = {'running': true, 'playing': playing, 'title': title, 'artist': artist, 'app': _appName('${j['app'] ?? ''}'), 'album': '${j['album'] ?? ''}',
      if (j['dur'] is num && (j['dur'] as num) > 0) ...{'pos': j['pos'], 'dur': j['dur'], 'upd': j['upd']}};
    final key = '$artist|$title';
    if (playing && key != _lastSong) {
      _lastSong = key;
      unawaited(_logSong(title, artist, '${_media['app']}'));
    }
  }

  /// Respuesta de 'now_playing': lo que suena (con portada). Sin el vigilante, el título de la ventana de Spotify.
  Future<Map<String, Object?>> _nowPlayingAny() async {
    var m = _mediaProc != null ? Map<String, Object?>.from(_media) : await _nowPlaying();
    if (m['running'] == true && m['app'] == null) m = {...m, 'app': 'Spotify'};
    // La portada nunca retrasa la respuesta: si no está en caché se busca aparte y llega en la siguiente consulta.
    if (m['playing'] == true && m['art'] == null) {
      final k = '${m['artist']}|${m['title']}';
      final c = _covers[k];
      if (c != null) {
        m = {...m, 'art': c};
      } else if (_coverBusy.add(k)) {
        unawaited(_cover('${m['artist']}', '${m['title']}').timeout(const Duration(seconds: 20), onTimeout: () => '').whenComplete(() => _coverBusy.remove(k)));
      }
    }
    return m;
  }
}

Future<void> _logSong(String title, String artist, String app) async {
  try {
    final f = File('$kairoDir${Platform.pathSeparator}listening.jsonl');
    // La misma canción en los últimos 15 min (p. ej. tras reiniciar Kairo) no se apunta otra vez.
    if (await f.exists()) {
      final raf = await f.open();
      try {
        final len = await raf.length();
        await raf.setPosition(len > 1024 ? len - 1024 : 0);
        final tail = utf8.decode(await raf.read(1024), allowMalformed: true).trim().split('\n').last;
        final j = jsonDecode(tail) as Map;
        if (j['title'] == title && j['artist'] == artist && DateTime.now().millisecondsSinceEpoch - (j['ts'] as num) < 15 * 60000) return;
      } catch (_) {
      } finally {
        await raf.close();
      }
    }
    await f.writeAsString('${jsonEncode({'ts': DateTime.now().millisecondsSinceEpoch, 'title': title, 'artist': artist, 'app': app})}\n',
        mode: FileMode.append, flush: true);
    // Como mucho unas 5000 canciones: si crece, se quedan las últimas 4000.
    if (await f.length() > 900 * 1024) {
      final l = await f.readAsLines();
      await f.writeAsString('${l.skip(l.length - 4000).join('\n')}\n');
    }
  } catch (_) {}
}

// ───────────── Historial del portapapeles (1.2) ─────────────
// Las últimas 20 cosas copiadas en la PC, SOLO en memoria (nunca se guardan en disco y se pierden al cerrar Kairo).
// Lo que parece una contraseña o clave (una sola «palabra» con letras, números y símbolos) no se apunta.
final clipHistory = <Map<String, Object?>>[];
String _clipLast = '';
int? _clipN;
final int Function()? _clipSeq = Platform.isWindows ? ffi.DynamicLibrary.open('user32.dll').lookupFunction<ffi.Uint32 Function(), int Function()>('GetClipboardSequenceNumber') : null;

bool _looksSecret(String t) {
  final s = t.trim();
  if (s.contains(RegExp(r'\s')) || s.length < 8 || s.length > 200) return false;
  final kinds = [RegExp(r'[a-z]'), RegExp(r'[A-Z]'), RegExp(r'[0-9]'), RegExp(r'[^A-Za-z0-9]')].where((r) => r.hasMatch(s)).length;
  return kinds >= 3 || RegExp(r'^(sk|pk|ghp|gho|xox[abp]|AIza|eyJ)[-_A-Za-z0-9.]{10,}').hasMatch(s);
}

extension _Clip on HostServer {
  void _startClip() {
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
    Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!HostSettings.instance.get<bool>('clipHistory')) return;
      // Windows numera cada copia: si el número no cambió, no hace falta leer nada.
      final n = _clipSeq?.call();
      if (n != null && n == _clipN) return;
      _clipN = n;
      try {
        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
        if (t.isEmpty || t == _clipLast) return;
        _clipLast = t;
        if (t.length > 5000 || _looksSecret(t)) return;
        clipHistory.removeWhere((e) => e['text'] == t);
        clipHistory.insert(0, {'text': t, 'ts': DateTime.now().millisecondsSinceEpoch});
        if (clipHistory.length > 20) clipHistory.removeLast();
      } catch (_) {}
    });
  }
}
