import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Registro persistente de acciones: %APPDATA%\Kairo\actions.jsonl (una línea JSON por acción).
class ActionLog {
  final recent = ValueNotifier<List<Map<String, Object?>>>([]);
  late File _f;
  bool _ready = false;

  Future<void> load() async {
    if (_ready) return;
    final base = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    final d = Directory('$base${Platform.pathSeparator}Kairo');
    await d.create(recursive: true);
    _f = File('${d.path}${Platform.pathSeparator}actions.jsonl');
    _ready = true;
    if (await _f.exists()) {
      final lines = await _f.readAsLines();
      final out = <Map<String, Object?>>[];
      for (final l in lines.length > 100 ? lines.sublist(lines.length - 100) : lines) {
        try {
          out.add(Map<String, Object?>.from(jsonDecode(l) as Map));
        } catch (_) {}
      }
      recent.value = out;
    }
  }

  Future<void> add(Map<String, Object?> e) async {
    await _f.writeAsString('${jsonEncode(e)}\n', mode: FileMode.append, flush: true);
    final l = [...recent.value, e];
    recent.value = l.length > 100 ? l.sublist(l.length - 100) : l;
  }

  List<Map<String, Object?>> last(int n) {
    final l = recent.value;
    return l.length > n ? l.sublist(l.length - n) : l;
  }
}
