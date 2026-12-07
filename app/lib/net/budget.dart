import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Presupuesto diario de tokens. Cuenta los tokens que informan las IAs y avisa al llegar al 80 % y al 100 %.
/// Archivo: %APPDATA%\Kairo\budget.json
class TokenBudget {
  final info = ValueNotifier<String>('Tokens hoy: 0 (sin límite)');
  int used = 0, limit = 0;
  bool block = false, _w80 = false, _w100 = false;
  String _day = '';
  late File _f;
  bool _ready = false;

  String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  String _k(int n) => n >= 1000000 ? '${(n / 1000000).toStringAsFixed(1)} M' : n >= 1000 ? '${(n / 1000).toStringAsFixed(1)} k' : '$n';

  void _roll() {
    if (_day != _today()) {
      _day = _today();
      used = 0;
      _w80 = _w100 = false;
    }
  }

  void _refresh() {
    _roll();
    info.value = limit > 0 ? 'Tokens hoy: ${_k(used)} de ${_k(limit)} (${(used * 100 / limit).round()} %)' : 'Tokens hoy: ${_k(used)} (sin límite)';
  }

  Future<void> load() async {
    final dir = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    _f = File('$dir${Platform.pathSeparator}Kairo${Platform.pathSeparator}budget.json');
    try {
      if (await _f.exists()) {
        final j = jsonDecode(await _f.readAsString()) as Map;
        _day = '${j['day'] ?? ''}';
        used = (j['used'] as num?)?.toInt() ?? 0;
        limit = (j['limit'] as num?)?.toInt() ?? 0;
        block = j['block'] == true;
        _w80 = j['w80'] == true;
        _w100 = j['w100'] == true;
      }
    } catch (_) {}
    _ready = true;
    _refresh();
  }

  Future<void> _save() async {
    if (!_ready) return;
    try {
      await _f.parent.create(recursive: true);
      await _f.writeAsString(jsonEncode({'day': _day, 'used': used, 'limit': limit, 'block': block, 'w80': _w80, 'w100': _w100}));
    } catch (_) {}
  }

  bool get exceeded {
    _roll();
    return limit > 0 && used >= limit;
  }

  /// Suma tokens; devuelve un aviso si se cruza el 80 % o el 100 %.
  String? add(int n) {
    _roll();
    used += n;
    String? notice;
    if (limit > 0) {
      if (!_w100 && used >= limit) {
        _w100 = _w80 = true;
        notice = 'Presupuesto diario de tokens agotado (${_k(used)} de ${_k(limit)})${block ? ': las IAs quedan en pausa hasta mañana' : ''}';
      } else if (!_w80 && used >= limit * 0.8) {
        _w80 = true;
        notice = 'Has usado el 80 % del presupuesto diario de tokens (${_k(used)} de ${_k(limit)})';
      }
    }
    _refresh();
    _save();
    return notice;
  }

  Future<void> set(int newLimit, bool newBlock) async {
    limit = newLimit < 0 ? 0 : newLimit;
    block = newBlock;
    _w80 = _w100 = false;
    _refresh();
    await _save();
  }

  Map<String, dynamic> toJson() {
    _refresh();
    return {'used': used, 'limit': limit, 'block': block, 'info': info.value};
  }
}
