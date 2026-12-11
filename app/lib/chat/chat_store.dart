import '../app_paths.dart';
import 'dart:convert';
import 'dart:io';
import '../net/pairing.dart' show b64url, randomBytes;

final _idRe = RegExp(r'^[A-Za-z0-9_-]{6,32}$');
bool validId(String s) => _idRe.hasMatch(s);
int _now() => DateTime.now().millisecondsSinceEpoch;

/// Historial de chats en el PC: un JSON por chat en %APPDATA%\Kairo\chats.
/// Campos opcionales por chat: summary (resumen de mensajes viejos) y sumN (cuántos mensajes cubre).
class ChatStore {
  late Directory _d;
  bool _ready = false;
  Future<void> _q = Future.value();

  /// Serializa las escrituras para que resumen y mensajes nuevos no se pisen.
  Future<T> _lock<T>(Future<T> Function() f) {
    final r = _q.then((_) => f());
    _q = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<void> load() async {
    if (_ready) return;
    final base = appDataBase;
    _d = Directory('$base${Platform.pathSeparator}Kairo${Platform.pathSeparator}chats');
    await _d.create(recursive: true);
    _ready = true;
  }

  File _f(String id) => File('${_d.path}${Platform.pathSeparator}$id.json');

  /// Índice en memoria de los chats guardados (id → título, fecha, fijado, archivado).
  /// Se construye una vez y se mantiene al guardar o borrar: la lista ya no lee todos los archivos.
  Map<String, Map<String, Object?>>? _index;

  /// Avisa de que la lista cambió (crear, borrar, renombrar, mensaje nuevo).
  void Function()? onChanged;

  Map<String, Object?> _meta(Map<String, dynamic> c) =>
      {'id': c['id'], 'title': c['title'], 'updated': c['updated'], 'pinned': c['pinned'] == true, 'archived': c['archived'] == true, ...lastOf(c)};

  /// Lo último que pasó en un chat, en una línea: `last` (texto), `acts` (hubo acciones) y `n` (mensajes).
  static Map<String, Object?> lastOf(Map<String, dynamic> c) {
    final l = [for (final m in (c['messages'] as List? ?? const [])) m as Map];
    final u = l.lastIndexWhere((m) => m['role'] == 'user');
    final tail = u < 0 ? l : l.sublist(u + 1);
    final acts = [for (final m in tail) if (m['role'] == 'action') '${m['text']}'];
    final said = tail.where((m) => m['role'] == 'model').lastOrNull?['text'];
    var t = acts.isNotEmpty && acts.length < 3 ? acts.map((a) => a.replaceFirst(RegExp(r'^[✓✗⚠⏳⏰]\s*'), '')).join(', ') : '${said ?? acts.lastOrNull ?? ''}';
    t = t.replaceAll(RegExp(r'[*`#>|]|^\s*[-•]\s+', multiLine: true), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    // Textos cortos (o vacíos, en un chat recién creado): no hay nada que recortar.
    final dot = t.length < 20 ? -1 : t.indexOf(RegExp(r'[.!?]\s'), 20);
    if (dot > 0 && dot < 110) t = t.substring(0, dot + 1);
    if (t.length > 110) t = '${t.substring(0, 109).trimRight()}…';
    if (t.endsWith('.') && !t.endsWith('..')) t = t.substring(0, t.length - 1);
    return {'last': t, 'acts': acts.isNotEmpty, 'n': l.length};
  }

  /// Chats de incógnito: viven solo en memoria y desaparecen al cerrar Kairo.
  final _mem = <String, Map<String, dynamic>>{};

  Future<Map<String, dynamic>?> get(String id) async {
    if (!validId(id)) return null;
    final m = _mem[id];
    if (m != null) return m;
    final f = _f(id);
    if (!await f.exists()) return null;
    try {
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _put(Map<String, dynamic> c) async {
    if (c['incognito'] == true) {
      _mem[c['id'] as String] = c;
      onChanged?.call();
      return;
    }
    final f = _f(c['id'] as String), tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(c));
    await tmp.rename(f.path); // escritura atómica: un corte de luz no deja el chat a medias
    _index?[c['id'] as String] = _meta(c);
    onChanged?.call();
  }

  Future<String> create({bool incognito = false}) async {
    final id = b64url(randomBytes(9));
    await _put({'id': id, 'title': incognito ? 'Incógnito' : 'Chat nuevo', 'updated': _now(), 'messages': [], if (incognito) 'incognito': true});
    return id;
  }

  /// Fijar, archivar o renombrar.
  Future<bool> setMeta(String id, {String? title, bool? pinned, bool? archived}) => _lock(() async {
        final c = await get(id);
        if (c == null) return false;
        if (title != null) {
          final t = title.replaceAll(RegExp(r'[\x00-\x1F]'), ' ').trim();
          if (t.isEmpty || t.length > 80) return false;
          c['title'] = t;
          c['renamed'] = true;
        }
        if (pinned != null) c['pinned'] = pinned;
        if (archived != null) c['archived'] = archived;
        await _put(c);
        return true;
      });

  /// Borra los chats no fijados sin actividad en [days] días. Devuelve cuántos borró.
  Future<int> purgeOlderThan(int days) async {
    if (days <= 0) return 0;
    final cut = _now() - days * 86400000;
    var n = 0;
    for (final c in await list()) {
      if (c['pinned'] == true || c['incognito'] == true) continue;
      if (((c['updated'] as int?) ?? _now()) < cut && await delete('${c['id']}')) n++;
    }
    return n;
  }

  Future<void> append(String id, String role, String text) => _lock(() async {
        final c = await get(id);
        if (c == null) return;
        (c['messages'] as List).add({'role': role, 'text': text, 'ts': _now()});
        if (role == 'user' && c['title'] == 'Chat nuevo' && c['renamed'] != true) {
          final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
          // Un comando con barra (/vol 40, /sistema…) no da nombre al chat: se espera a un mensaje normal.
          if (!t.startsWith('/') && t.isNotEmpty) c['title'] = t.length > 40 ? '${t.substring(0, 40)}…' : t;
        }
        c['updated'] = _now();
        await _put(c);
      });

  Future<void> setSummary(String id, String summary, int upTo) => _lock(() async {
        final c = await get(id);
        if (c == null) return;
        c['summary'] = summary;
        c['sumN'] = upTo;
        await _put(c);
      });

  /// Borra un chat (no afecta a los recuerdos).
  Future<bool> delete(String id) => _lock(() async {
        if (!validId(id)) return false;
        if (_mem.remove(id) != null) {
          onChanged?.call();
          return true;
        }
        _index?.remove(id);
        onChanged?.call();
        final f = _f(id);
        if (!await f.exists()) return false;
        await f.delete();
        return true;
      });

  /// Exporta todos los chats a un archivo JSON en Documentos\Kairo. Devuelve la ruta.
  Future<String> exportAll() async {
    final all = <Object?>[];
    for (final c in await list()) {
      final full = await get('${c['id']}');
      if (full != null) all.add(full);
    }
    final home = userHome;
    final dir = Directory('$home${Platform.pathSeparator}Documents${Platform.pathSeparator}Kairo');
    await dir.create(recursive: true);
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final f = File('${dir.path}${Platform.pathSeparator}chats_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.json');
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert({'version': 1, 'exported': n.toIso8601String(), 'chats': all}));
    return f.path;
  }

  Future<List<Map<String, Object?>>> list() async {
    var idx = _index;
    if (idx == null) {
      idx = <String, Map<String, Object?>>{};
      await for (final e in _d.list()) {
        if (e is File && e.path.endsWith('.json')) {
          try {
            final c = jsonDecode(await e.readAsString()) as Map<String, dynamic>;
            idx['${c['id']}'] = _meta(c);
          } catch (_) {}
        }
      }
      _index = idx;
    }
    final out = <Map<String, Object?>>[for (final v in idx.values) {...v}];
    for (final c in _mem.values) {
      out.add({'id': c['id'], 'title': c['title'], 'updated': c['updated'], 'incognito': true, ...lastOf(c)});
    }
    out.sort((a, b) {
      final p = (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0);
      return p != 0 ? p : (b['updated'] as int).compareTo(a['updated'] as int);
    });
    return out;
  }
}
