import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Recuperación de datos del anfitrión: restaurar una copia (se aplica al reiniciar) y apartar archivos dañados.
class Recovery {
  static final info = ValueNotifier<String>('');
  static String get dir => '${Platform.environment['APPDATA'] ?? Directory.systemTemp.path}${Platform.pathSeparator}Kairo';
  static final _nameRx = RegExp(r'^(kairo|pre_restore)_[0-9_]+\.zip$');

  /// Copias disponibles, la más reciente primero.
  static Future<List<String>> backups() async {
    final d = Directory('$dir${Platform.pathSeparator}backups');
    if (!await d.exists()) return [];
    final l = <String>[
      await for (final e in d.list())
        if (e is File) e.uri.pathSegments.last
    ].where(_nameRx.hasMatch).toList()
      ..sort((a, b) => b.compareTo(a));
    return l;
  }

  /// Programa la restauración: se aplica al abrir Kairo la próxima vez (antes de cargar los datos).
  static Future<void> requestRestore(String name) async {
    if (!_nameRx.hasMatch(name)) throw ArgumentError('copia no válida');
    final f = File('$dir${Platform.pathSeparator}restore.pending');
    await f.parent.create(recursive: true);
    await f.writeAsString(name);
  }

  /// Debe ejecutarse al arrancar, ANTES de cargar los datos.
  static Future<void> startupCheck() async {
    final notes = <String>[];
    try {
      await _applyPending(notes);
    } catch (e) {
      notes.add('No se pudo restaurar: ${e.runtimeType}');
    }
    try {
      await _quarantine(notes);
    } catch (_) {}
    info.value = notes.join(' · ');
  }

  static const _script = r'''
$ErrorActionPreference = 'Stop'
$src = Join-Path $env:APPDATA 'Kairo'
$dst = Join-Path $src 'backups'
$pre = 'pre_restore_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '.zip'
$files = @(Get-ChildItem $src -Exclude 'backups')
if ($files.Count -gt 0) { Compress-Archive -Path $files.FullName -DestinationPath (Join-Path $dst $pre) -Force }
Expand-Archive -Path (Join-Path $dst '@NAME@') -DestinationPath $src -Force
Get-ChildItem $dst -Filter 'pre_restore_*.zip' | Sort-Object Name -Descending | Select-Object -Skip 3 | Remove-Item -Force
''';

  static Future<void> _applyPending(List<String> notes) async {
    final p = File('$dir${Platform.pathSeparator}restore.pending');
    if (!await p.exists()) return;
    final name = (await p.readAsString()).trim();
    await p.delete(); // se borra primero: así un fallo no se repite en cada arranque
    if (!_nameRx.hasMatch(name)) {
      notes.add('Restauración ignorada (nombre no válido)');
      return;
    }
    if (!await File('$dir${Platform.pathSeparator}backups${Platform.pathSeparator}$name').exists()) {
      notes.add('La copia $name ya no existe');
      return;
    }
    final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', _script.replaceAll('@NAME@', name)]).timeout(const Duration(minutes: 3));
    notes.add(r.exitCode == 0
        ? 'Restaurada la copia $name (antes se guardó una copia del estado previo)'
        : 'La restauración falló: ${'${r.stderr}'.trim().split('\n').first}');
  }

  /// Aparta los .json ilegibles o vacíos (se renombran a .corrupt-…) para que no impidan arrancar.
  static Future<void> _quarantine(List<String> notes) async {
    final root = Directory(dir);
    if (!await root.exists()) return;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final sep = Platform.pathSeparator;
    await for (final e in root.list(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.json') || e.path.contains('${sep}backups$sep')) continue;
      try {
        final t = await e.readAsString();
        if (t.trim().isEmpty) throw const FormatException('vacío');
        jsonDecode(t);
      } catch (_) {
        try {
          await e.rename('${e.path}.corrupt-$ts');
          notes.add('Archivo dañado apartado: ${e.uri.pathSegments.last}');
        } catch (_) {}
      }
    }
  }
}
