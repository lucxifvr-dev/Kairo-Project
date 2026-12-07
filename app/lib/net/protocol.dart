import 'dart:convert';
import 'dart:math';

const protocolVersion = 1;
const defaultPort = 8765;

final _rnd = Random.secure();
String _newId() => List.generate(12, (_) => _rnd.nextInt(16).toRadixString(16)).join();

class Envelope {
  Envelope(this.type, {String? id, this.replyTo, this.payload = const {}, int? ts})
      : id = id ?? _newId(),
        ts = ts ?? DateTime.now().millisecondsSinceEpoch;
  final String id, type;
  final String? replyTo;
  final int ts;
  final Map<String, Object?> payload;

  String encode() => jsonEncode({
        'v': protocolVersion,
        'id': id,
        'type': type,
        'ts': ts,
        if (replyTo != null) 're': replyTo,
        'p': payload,
      });

  static Envelope? decode(Object? raw) {
    try {
      if (raw is! String) return null;
      final m = jsonDecode(raw);
      if (m is! Map || m['v'] != protocolVersion || m['id'] is! String || m['type'] is! String) return null;
      final p = m['p'];
      return Envelope(
        m['type'] as String,
        id: m['id'] as String,
        replyTo: m['re'] as String?,
        ts: m['ts'] as int?,
        payload: p is Map ? p.cast<String, Object?>() : const {},
      );
    } catch (_) {
      return null;
    }
  }
}
