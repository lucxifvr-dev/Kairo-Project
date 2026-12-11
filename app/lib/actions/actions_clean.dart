part of 'actions.dart';

// ───────────── Limpieza de la PC (1.2) ─────────────
// Primero se mide (clean_pc_preview, libre) y después se borra (clean_pc, pide confirmación).
// Solo toca: archivos temporales del usuario con más de 24 h, la Papelera y la caché de miniaturas.
// Nunca toca Documentos, Descargas, Escritorio ni archivos de programas.

final _cleanActs = <_Act>[
  _Act('clean_pc_preview', 'Mide cuánto espacio se liberaría limpiando la PC (temporales de más de 24 h, Papelera, miniaturas). No borra nada: úsalo antes de clean_pc para enseñar el resumen al usuario.', _cleanPreview),
  _Act('clean_pc', 'Limpia la PC: borra temporales de más de 24 h, vacía la Papelera y la caché de miniaturas. Antes llama a clean_pc_preview y muestra el resumen. El usuario debe confirmarlo.', _cleanRun,
      props: {'recycle_bin': {'type': 'boolean', 'description': 'Vaciar también la Papelera (por defecto sí)'}},
      risk: Risk.confirm,
      describe: (a) => a['recycle_bin'] == false ? 'Limpiar temporales y miniaturas (sin tocar la Papelera)' : 'Limpiar temporales, miniaturas y vaciar la Papelera'),
];

const _cleanPs = r'''
$cut = (Get-Date).AddHours(-24)
$tmp = @($env:TEMP, "$env:LOCALAPPDATA\Temp") | Select-Object -Unique | Where-Object { Test-Path $_ }
$files = foreach ($d in $tmp) { Get-ChildItem -LiteralPath $d -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt $cut } }
$thumbDir = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
$thumbs = Get-ChildItem -LiteralPath $thumbDir -Filter 'thumbcache_*.db' -Force -ErrorAction SilentlyContinue
$sh = New-Object -ComObject Shell.Application
$bin = $sh.NameSpace(10)
$binBytes = 0; $binN = 0
foreach ($i in $bin.Items()) { $binN++; try { $binBytes += [int64]$i.ExtendedProperty('Size') } catch {} }
$t = ($files | Measure-Object Length -Sum).Sum; if (-not $t) { $t = 0 }
$m = ($thumbs | Measure-Object Length -Sum).Sum; if (-not $m) { $m = 0 }
if ('@RUN@' -eq '1') {
  $freed = 0; $fail = 0
  foreach ($f in $files) { try { $l = $f.Length; Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $freed += $l } catch { $fail++ } }
  foreach ($f in $thumbs) { try { $l = $f.Length; Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $freed += $l } catch { $fail++ } }
  if ('@BIN@' -eq '1' -and $binN -gt 0) { try { Clear-RecycleBin -Force -ErrorAction Stop; $freed += $binBytes } catch { $fail++ } }
  [pscustomobject]@{ freed = $freed; busy = $fail } | ConvertTo-Json -Compress
} else {
  [pscustomobject]@{ temp = $t; tempN = @($files).Count; thumbs = $m; bin = $binBytes; binN = $binN } | ConvertTo-Json -Compress
}
''';

String _mb(num b) => b >= 1 << 30 ? '${(b / (1 << 30)).toStringAsFixed(1)} GB' : '${(b / (1 << 20)).round()} MB';

Future<ActionResult> _cleanPreview(Map<String, dynamic> a) async {
  final j = jsonDecode(await _ps(_cleanPs.replaceAll('@RUN@', '0').replaceAll('@BIN@', '0'))) as Map;
  final t = (j['temp'] as num?) ?? 0, m = (j['thumbs'] as num?) ?? 0, b = (j['bin'] as num?) ?? 0;
  return ActionResult(true, 'Se pueden liberar unos ${_mb(t + m + b)}', {
    'temp': '${_mb(t)} en ${j['tempN']} archivos temporales',
    'thumbnails': _mb(m),
    'recycle_bin': '${_mb(b)} en ${j['binN']} elementos',
    'note': 'Los archivos en uso se saltan. No se toca nada personal.',
  });
}

Future<ActionResult> _cleanRun(Map<String, dynamic> a) async {
  final bin = a['recycle_bin'] != false;
  final out = await _ps(_cleanPs.replaceAll('@RUN@', '1').replaceAll('@BIN@', bin ? '1' : '0')).timeout(const Duration(seconds: 145));
  final j = jsonDecode(out) as Map;
  final f = (j['freed'] as num?) ?? 0, busy = (j['busy'] as num?) ?? 0;
  return ActionResult(true, 'Liberados ${_mb(f)}${busy > 0 ? ' ($busy archivos en uso se dejaron)' : ''}', {'freed_bytes': f});
}
