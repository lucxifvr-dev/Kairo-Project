import 'dart:io';

/// Registro de errores no controlados: %APPDATA%\Kairo\errors.log (máx. 512 KB).
/// Se ocultan claves, tokens y cadenas largas que parezcan secretos.
class ErrorLog {
  static String get _path => '${Platform.environment['APPDATA'] ?? Directory.systemTemp.path}${Platform.pathSeparator}Kairo${Platform.pathSeparator}errors.log';

  static String _clean(String s) => s
      .replaceAllMapped(RegExp(r'(key|token|secret|authorization)=[^&\s]+', caseSensitive: false), (m) => '${m[1]}=***')
      .replaceAll(RegExp(r'Bearer\s+\S+', caseSensitive: false), 'Bearer ***')
      .replaceAll(RegExp(r'[A-Za-z0-9_\-]{32,}'), '***');

  static void write(Object e, StackTrace? s, [String where = '']) {
    try {
      final f = File(_path);
      f.parent.createSync(recursive: true);
      if (f.existsSync() && f.lengthSync() > 512 * 1024) f.writeAsStringSync('');
      final head = '${DateTime.now().toIso8601String()} $where ${e.runtimeType}: ${'$e'.split('\n').first}';
      final st = s == null ? '' : '\n${s.toString().split('\n').take(5).join('\n')}';
      f.writeAsStringSync('${_clean('$head$st')}\n\n', mode: FileMode.append);
    } catch (_) {}
  }

  static List<String> recent([int n = 40]) {
    try {
      final f = File(_path);
      if (!f.existsSync()) return [];
      final l = f.readAsLinesSync().where((x) => x.trim().isNotEmpty).toList();
      return l.length > n ? l.sublist(l.length - n) : l;
    } catch (_) {
      return [];
    }
  }

  /// Número de errores registrados (cada uno empieza con su fecha).
  static int count() => recent(100000).where((l) => RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(l)).length;

  static void clear() {
    try {
      File(_path).writeAsStringSync('');
    } catch (_) {}
  }
}
