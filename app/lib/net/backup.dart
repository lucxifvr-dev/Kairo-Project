import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_paths.dart';
import 'stores.dart' show HostSettings;

/// Copia automática diaria de los datos de Kairo en el PC (chats, memoria, dispositivos…).
/// Guarda ZIP en %APPDATA%\Kairo\backups (las últimas 7). Las claves de las IAs no están en esa carpeta.
class BackupService {
  final info = ValueNotifier<String>('Copias automáticas: aún sin hacer');
  Timer? _t;
  bool _busy = false;

  String get _dir => '${appDataBase}${Platform.pathSeparator}Kairo';

  static const _script = r'''
$ErrorActionPreference = 'Stop'
$src = Join-Path $env:APPDATA 'Kairo'
if (-not (Test-Path $src)) { 'EMPTY'; exit 0 }
$dst = Join-Path $src 'backups'
New-Item -ItemType Directory -Force $dst | Out-Null
$files = @(Get-ChildItem $src -Exclude 'backups')
if ($files.Count -eq 0) { 'EMPTY'; exit 0 }
$name = 'kairo_' + (Get-Date -Format 'yyyyMMdd') + '.zip'
Compress-Archive -Path $files.FullName -DestinationPath (Join-Path $dst $name) -Force
Get-ChildItem $dst -Filter 'kairo_*.zip' | Sort-Object Name -Descending | Select-Object -Skip 7 | Remove-Item -Force
$name
''';

  String _two(int n) => n.toString().padLeft(2, '0');
  String _fmt(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
  String get _today {
    final d = DateTime.now();
    return '${d.year}${_two(d.month)}${_two(d.day)}';
  }

  Future<void> start() async {
    await _refreshInfo();
    unawaited(maybeRun());
    _t?.cancel();
    _t = Timer.periodic(const Duration(hours: 1), (_) => maybeRun());
  }

  Future<void> _refreshInfo() async {
    try {
      final d = Directory('$_dir${Platform.pathSeparator}backups');
      if (!await d.exists()) return;
      final l = [
        await for (final e in d.list())
          if (e is File && e.path.contains('kairo_')) e
      ]..sort((a, b) => a.path.compareTo(b.path));
      if (l.isEmpty) return;
      final f = l.last;
      info.value = 'Última copia: ${_fmt(await f.lastModified())} (${f.uri.pathSegments.last}; se guardan las últimas 7)';
    } catch (_) {}
  }

  /// Hace una copia si hoy aún no existe.
  Future<void> maybeRun() async {
    if (HostSettings.instance.values.value['autoBackup'] == false) return;
    try {
      if (await File('$_dir${Platform.pathSeparator}backups${Platform.pathSeparator}kairo_$_today.zip').exists()) return;
    } catch (_) {}
    await runNow();
  }

  Future<void> runNow() async {
    if (_busy) return;
    _busy = true;
    final before = info.value;
    info.value = 'Haciendo copia…';
    try {
      final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', _script]).timeout(const Duration(minutes: 2));
      final lines = '${r.stdout}'.trim().split('\n');
      final out = lines.isEmpty ? '' : lines.last.trim();
      if (r.exitCode == 0 && out.startsWith('kairo_')) {
        info.value = 'Última copia: ${_fmt(DateTime.now())} ($out; se guardan las últimas 7)';
      } else if (out == 'EMPTY') {
        info.value = before;
      } else {
        info.value = 'La copia falló: ${'${r.stderr}'.trim().split('\n').first}';
      }
    } catch (e) {
      info.value = 'La copia falló: $e';
    }
    _busy = false;
  }

  void dispose() => _t?.cancel();
}
