import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Tareas programadas del anfitrión. Archivo: %APPDATA%\Kairo\schedule.json
/// Cada tarea: id, text, time (HH:mm), repeat (daily | weekdays | once), enabled, last (día de la última ejecución).
class ScheduleStore {
  final tasks = ValueNotifier<List<Map<String, dynamic>>>([]);
  late File _f;
  bool _ready = false;

  String _two(int n) => n.toString().padLeft(2, '0');
  String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  Future<void> load() async {
    final dir = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    _f = File('$dir${Platform.pathSeparator}Kairo${Platform.pathSeparator}schedule.json');
    try {
      if (await _f.exists()) {
        final l = jsonDecode(await _f.readAsString()) as List;
        tasks.value = [for (final e in l) Map<String, dynamic>.from(e as Map)];
      }
    } catch (_) {}
    _ready = true;
  }

  Future<void> _save() async {
    if (!_ready) return;
    try {
      await _f.parent.create(recursive: true);
      await _f.writeAsString(jsonEncode(tasks.value));
    } catch (_) {}
  }

  Future<void> add(String text, String time, String repeat) async {
    final t = text.trim();
    final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time);
    if (t.isEmpty || t.length > 500 || m == null || int.parse(m.group(1)!) > 23 || int.parse(m.group(2)!) > 59 || !const {'daily', 'weekdays', 'once'}.contains(repeat) || tasks.value.length >= 30) {
      throw ArgumentError('tarea no válida');
    }
    tasks.value = [
      ...tasks.value,
      {'id': DateTime.now().microsecondsSinceEpoch.toRadixString(36), 'text': t, 'time': time, 'repeat': repeat, 'enabled': true, 'last': ''}
    ];
    await _save();
  }

  Future<void> remove(String id) async {
    tasks.value = [for (final t in tasks.value) if (t['id'] != id) t];
    await _save();
  }

  Future<void> toggle(String id, bool on) async {
    tasks.value = [for (final t in tasks.value) t['id'] == id ? {...t, 'enabled': on} : t];
    await _save();
  }

  Future<void> markRun(String id, {DateTime? now}) async {
    final today = _day(now ?? DateTime.now());
    tasks.value = [
      for (final t in tasks.value)
        t['id'] == id ? {...t, 'last': today, if (t['repeat'] == 'once') 'enabled': false} : t
    ];
    await _save();
  }

  /// Tareas que toca ejecutar ahora: hora cumplida hace menos de 15 min y aún no ejecutadas hoy.
  List<Map<String, dynamic>> due(DateTime now) {
    final out = <Map<String, dynamic>>[];
    for (final t in tasks.value) {
      if (t['enabled'] != true || t['last'] == _day(now)) continue;
      if (t['repeat'] == 'weekdays' && now.weekday > 5) continue;
      final p = '${t['time']}'.split(':');
      if (p.length != 2) continue;
      final at = DateTime(now.year, now.month, now.day, int.tryParse(p[0]) ?? 0, int.tryParse(p[1]) ?? 0);
      if (now.isBefore(at) || now.difference(at).inMinutes > 15) continue;
      out.add(t);
    }
    return out;
  }
}
