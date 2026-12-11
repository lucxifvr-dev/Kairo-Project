part of 'actions.dart';

// ───────────── IA y documentos (1.2, tanda 4) ─────────────
// Comparar documentos, leer el texto de la pantalla (OCR de Windows), crear imágenes (gratis) y deshacer la última acción.

final _docActs = <_Act>[
  _Act('compare_documents', 'Compara dos documentos (Word, PDF o texto) y dice qué líneas cambian entre uno y otro.', _compareDocs,
      props: {'a': _pathProp, 'b': _pathProp}, required: ['a', 'b']),
  _Act('screen_ocr', 'Lee TODO el texto visible en la pantalla con el OCR de Windows (para traducirlo, copiarlo o explicarlo). Requiere el control de pantalla activado.', _screenOcr),
  _Act('generate_image', 'Crea una imagen a partir de una descripción (servicio gratuito Pollinations) y la abre. Se guarda en Documentos/Kairo/Imágenes. La descripción se envía a ese servicio.', _genImage,
      props: {'prompt': {'type': 'string', 'description': 'Descripción en inglés o español'}}, required: ['prompt'], describe: (a) => 'Crear imagen: ${_short(a['prompt'])}'),
  _Act('undo_last', 'Deshace la última acción que se puede deshacer (volumen, plan de energía, ordenar Descargas, comprimir o descomprimir).', (a) async {
    if (_undo.isEmpty) return ActionResult(false, 'No hay nada que deshacer');
    final u = _undo.removeLast();
    if (_undoTs.isNotEmpty) _undoTs.removeLast();
    try {
      await u.$2();
      return ActionResult(true, 'Deshecho: ${u.$1}');
    } catch (_) {
      return ActionResult(false, 'No se pudo deshacer: ${u.$1}');
    }
  }, risk: Risk.confirm, describe: (a) => _undo.isEmpty ? 'Deshacer (no hay nada)' : 'Deshacer: ${_undo.last.$1}'),
];

// ── Deshacer ──
final _undo = <(String, Future<void> Function())>[];
final _undoTs = <int>[]; // momento de cada acción que se puede deshacer

/// Momento (ms) de la última acción que todavía se puede deshacer, o null.
int? get lastUndoTs => _undoTs.lastOrNull;

/// Estado previo necesario para deshacer [name] (o null si no se puede deshacer).
Future<Object?> _prepareUndo(String name, Map<String, dynamic> args) async {
  if (!Platform.isWindows) return null;
  try {
    switch (name) {
      case 'set_volume':
        return (await _getVolume({})).data['percent'];
      case 'set_power_plan':
        final r = await Process.run('powercfg', ['/getactivescheme']);
        return RegExp(r'[0-9a-f]{8}-[0-9a-f-]{27}', caseSensitive: false).firstMatch('${r.stdout}')?[0];
      case 'organize_downloads' || 'zip_files' || 'unzip_file':
        return true;
    }
  } catch (_) {}
  return null;
}

void _pushUndo(String name, Map<String, dynamic> args, ActionResult r, Object prev) {
  final (String, Future<void> Function())? u = switch (name) {
    'set_volume' => ('volumen al $prev %', () async => _setVolume({'percent': prev})),
    'set_power_plan' => ('plan de energía anterior', () async => Process.run('powercfg', ['/setactive', '$prev'])),
    'organize_downloads' => (
        'ordenar Descargas',
        () async {
          for (final m in ((r.data['moves'] as List?) ?? const []).reversed) {
            final (from, to) = ('${(m as List)[0]}', '${m[1]}');
            if (File(to).existsSync() && !File(from).existsSync()) File(to).renameSync(from);
          }
        }
      ),
    'zip_files' => ('crear ${_baseName('${r.data['zip']}')}', () async => File('${r.data['zip']}').deleteSync()),
    'unzip_file' => ('descomprimir en ${_baseName('${r.data['folder']}')}', () async => Directory('${r.data['folder']}').deleteSync(recursive: true)),
    _ => null,
  };
  if (u == null) return;
  _undo.add(u);
  _undoTs.add(DateTime.now().millisecondsSinceEpoch);
  if (_undo.length > 20) {
    _undo.removeAt(0);
    _undoTs.removeAt(0);
  }
}

// ── Comparar documentos ──
Future<String?> _docText(Object? path) async {
  final p = _resolve(path);
  if (p == null || !File(p).existsSync()) return null;
  final ext = p.toLowerCase().split('.').last;
  if (ext == 'pdf' || ext == 'docx') {
    final r = await _readDoc({'path': path, 'pages': 30});
    return r.ok ? '${r.data['content']}' : null;
  }
  if (!_isText(p) || File(p).lengthSync() > 5 * 1024 * 1024) return null;
  return File(p).readAsStringSync();
}

Future<ActionResult> _compareDocs(Map<String, dynamic> a) async {
  final ta = await _docText(a['a']), tb = await _docText(a['b']);
  if (ta == null || tb == null) return ActionResult(false, 'No pude leer los dos documentos (rutas permitidas: Documentos, Descargas, Escritorio)');
  List<String> lines(String t) => t.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty && !l.startsWith('--- Página')).take(3000).toList();
  final la = lines(ta), lb = lines(tb);
  final sa = la.toSet(), sb = lb.toSet();
  final removed = la.where((l) => !sb.contains(l)).toList(), added = lb.where((l) => !sa.contains(l)).toList();
  final same = la.where(sb.contains).length;
  final sim = la.isEmpty && lb.isEmpty ? 100 : (200 * same / (la.length + lb.length)).round();
  return ActionResult(true, sim == 100 ? 'Los documentos tienen el mismo texto' : 'Parecido $sim % · ${removed.length} líneas solo en el primero, ${added.length} solo en el segundo', {
    'only_in_a': removed.take(60).toList(),
    'only_in_b': added.take(60).toList(),
    'warning': _dataWarn,
  });
}

// ── Texto de la pantalla (OCR) ──
const _screenOcrPs = r'''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, System.Runtime.WindowsRuntime
$b = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size); $g.Dispose()
$tmp = [IO.Path]::Combine([IO.Path]::GetTempPath(), "kairo_ocr_$([guid]::NewGuid().ToString('N')).png")
$bmp.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
try {
  $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  function Await($op, [Type]$t) { $task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); $task.Wait(-1) | Out-Null; $task.Result }
  [void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
  [void][Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
  [void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
  $f = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($tmp)) ([Windows.Storage.StorageFile])
  $s = Await ($f.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
  $dec = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($s)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $sb = Await ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  $res = Await ($ocr.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult])
  $s.Dispose()
  ($res.Lines | ForEach-Object { $_.Text }) -join "`n"
} finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
''';

Future<ActionResult> _screenOcr(Map<String, dynamic> a) async {
  if (!Actions.screenEnabled.value) return ActionResult(false, 'Control de pantalla desactivado en el PC (se activa con el botón de la barra del anfitrión)');
  if (!Platform.isWindows) return ActionResult(false, 'Solo en Windows');
  final t = (await _ps(_screenOcrPs)).trim();
  if (t.isEmpty) return ActionResult(false, 'No encontré texto en la pantalla');
  return ActionResult(true, 'Texto de la pantalla (${t.length} caracteres)', {'text': t.length > 12000 ? '${t.substring(0, 12000)}…' : t, 'warning': _dataWarn});
}

// ── Crear imágenes ──
Future<ActionResult> _genImage(Map<String, dynamic> a) async {
  final prompt = '${a['prompt'] ?? ''}'.trim();
  if (prompt.isEmpty || prompt.length > 500) return ActionResult(false, 'Descripción vacía o demasiado larga');
  final u = Uri.https('image.pollinations.ai', '/prompt/${Uri.encodeComponent(prompt)}', {'width': '1024', 'height': '1024', 'nologo': 'true', 'safe': 'true'});
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final r = await (await c.getUrl(u)).close().timeout(const Duration(seconds: 100));
    if (r.statusCode != 200 || !'${r.headers.contentType}'.startsWith('image/')) return ActionResult(false, 'El servicio de imágenes no respondió (${r.statusCode}); prueba en un rato');
    final bytes = <int>[];
    await for (final ch in r) {
      bytes.addAll(ch);
      if (bytes.length > 15 * 1024 * 1024) break;
    }
    final dir = Directory('${_userDir('DOCUMENTS')}${_sep}Kairo${_sep}Imágenes')..createSync(recursive: true);
    final name = prompt.replaceAll(RegExp(r'[^\w áéíóúñÁÉÍÓÚÑ-]'), '').trim();
    final f = File('${dir.path}$_sep${name.length > 40 ? name.substring(0, 40) : name} ${DateTime.now().millisecondsSinceEpoch % 100000}.jpg');
    await f.writeAsBytes(bytes);
    if (Platform.isWindows) {
      await Process.run('explorer.exe', [f.path]);
    } else {
      await _openWith(f.path);
    }
    return ActionResult(true, 'Imagen creada y abierta: ${_baseName(f.path)}', {'path': f.path});
  } catch (_) {
    return ActionResult(false, 'No se pudo crear la imagen (¿sin internet?)');
  } finally {
    c.close();
  }
}
