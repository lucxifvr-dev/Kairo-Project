import 'dart:convert';
import 'dart:io';
import '../net/pairing.dart' show b64url, randomBytes;

/// Hechos duraderos del usuario: %APPDATA%\Kairo\memory.json
class MemoryStore {
  static const maxFacts = 50, maxLen = 300;
  late File _f;
  bool _ready = false;
  List<Map<String, dynamic>> _facts = [];

  Future<void> load() async {
    if (_ready) return;
    final base = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    final d = Directory('$base${Platform.pathSeparator}Kairo');
    await d.create(recursive: true);
    _f = File('${d.path}${Platform.pathSeparator}memory.json');
    if (await _f.exists()) {
      try {
        _facts = (jsonDecode(await _f.readAsString()) as List).cast<Map<String, dynamic>>();
      } catch (_) {}
    }
    _ready = true;
  }

  List<Map<String, dynamic>> get facts => List.unmodifiable(_facts);

  Future<void> _save() => _f.writeAsString(jsonEncode(_facts));

  Future<void> add(String text) async {
    var t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return;
    if (t.length > maxLen) t = t.substring(0, maxLen);
    if (_facts.any((x) => (x['text'] as String).toLowerCase() == t.toLowerCase())) return;
    if (_facts.length >= maxFacts) _facts.removeAt(0);
    _facts.add({'id': b64url(randomBytes(6)), 'text': t, 'ts': DateTime.now().millisecondsSinceEpoch});
    await _save();
  }

  Future<void> removeId(String id) async {
    final n = _facts.length;
    _facts.removeWhere((x) => x['id'] == id);
    if (_facts.length != n) await _save();
  }

  Future<void> forget(String q) async {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return;
    final n = _facts.length;
    _facts.removeWhere((x) => (x['text'] as String).toLowerCase().contains(s));
    if (_facts.length != n) await _save();
  }

  String block() => _facts.isEmpty
      ? ''
      : '\n\nDatos que el usuario pidió recordar:\n${_facts.map((x) => '- ${x['text']}').join('\n')}';
}
