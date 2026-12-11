part of 'actions.dart';

// ───────────── Tareas y agenda (1.2, tanda 5) ─────────────
// Lista de tareas compartida entre la PC y el móvil (se guarda en la PC). Las que tienen fecha avisan a su hora.

/// «2026-12-10 18:30», «18:30» (hoy, o mañana si ya pasó), «mañana 9:00» o «en 2 horas» → fecha; null si no se entiende.
DateTime? parseWhen(String s, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final t = s.trim().toLowerCase();
  if (t.isEmpty) return null;
  final rel = RegExp(r'^en (\d+) ?(min|minutos?|h|horas?|d[ií]as?)$').firstMatch(t);
  if (rel != null) {
    final v = int.parse(rel[1]!);
    final u = rel[2]!;
    return n.add(u.startsWith('min') ? Duration(minutes: v) : u.startsWith('h') ? Duration(hours: v) : Duration(days: v));
  }
  final full = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[ t](\d{1,2}):(\d{2}))?$').firstMatch(t);
  if (full != null) {
    return DateTime(int.parse(full[1]!), int.parse(full[2]!), int.parse(full[3]!), int.tryParse(full[4] ?? '') ?? 9, int.tryParse(full[5] ?? '') ?? 0);
  }
  final hm = RegExp(r'^(hoy|mañana|pasado mañana)?\s*(?:a las\s*)?(\d{1,2}):(\d{2})$').firstMatch(t);
  if (hm != null) {
    final add = switch (hm[1]) { 'mañana' => 1, 'pasado mañana' => 2, _ => 0 };
    var d = DateTime(n.year, n.month, n.day + add, int.parse(hm[2]!), int.parse(hm[3]!));
    if (hm[1] == null && d.isBefore(n)) d = d.add(const Duration(days: 1));
    return d.hour > 23 || d.minute > 59 ? null : d;
  }
  if (t == 'mañana') return DateTime(n.year, n.month, n.day + 1, 9);
  return null;
}

String _whenText(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  final hm = '${_two(d.hour)}:${_two(d.minute)}';
  final day = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  return switch (day) { 0 => 'hoy $hm', 1 => 'mañana $hm', -1 => 'ayer $hm', _ => '${_two(d.day)}/${_two(d.month)} $hm' };
}

Map<String, dynamic>? _findTask(Object? q) {
  final s = '${q ?? ''}'.trim().toLowerCase();
  if (s.isEmpty) return null;
  final l = Hub.instance.tasks.items.value;
  return l.where((t) => t['id'] == s).firstOrNull ??
      l.where((t) => t['done'] != true && '${t['text']}'.toLowerCase() == s).firstOrNull ??
      l.where((t) => t['done'] != true && '${t['text']}'.toLowerCase().contains(s)).firstOrNull ??
      // Si no hay pendiente, también vale una ya hecha (para poder borrarla).
      l.where((t) => '${t['text']}'.toLowerCase().contains(s)).firstOrNull;
}

final _taskActs = <_Act>[
  _Act('focus_mode',
      'Modo concentración: durante X minutos, si se abre una web o programa que distrae (YouTube, Instagram, TikTok, Reddit…), Kairo minimiza esa ventana. minutes=0 lo quita. Opcional: block = lista propia de palabras del título.',
      (a) async {
    final m = _int(a['minutes']) ?? 25;
    if (m <= 0) {
      Actions.focusUntil = null;
      return ActionResult(true, 'Modo concentración desactivado');
    }
    if (m > 480) return ActionResult(false, 'Máximo 8 horas');
    final own = [for (final x in (a['block'] as List? ?? const [])) '$x'.trim().toLowerCase()].where((x) => x.length >= 3).toList();
    Actions.focusBlock = own.isEmpty ? Actions.focusDefault : own;
    Actions.focusUntil = DateTime.now().add(Duration(minutes: m));
    final e = Actions.focusUntil!;
    return ActionResult(true, 'Modo concentración hasta las ${_two(e.hour)}:${_two(e.minute)}: aparto ${Actions.focusBlock.take(6).join(', ')}…');
  }, props: {
    'minutes': {'type': 'integer'},
    'block': {'type': 'array', 'items': {'type': 'string'}},
  }),
  _Act('add_task', 'Añade una tarea a la lista (se ve en la PC y en el móvil). Con when avisa a esa hora: «18:30», «mañana 9:00», «2026-12-24 10:00» o «en 2 horas».',
      (a) async {
    final t = '${a['text'] ?? ''}'.trim();
    if (t.isEmpty || t.length > 300) return ActionResult(false, 'Tarea vacía o demasiado larga');
    final w = '${a['when'] ?? ''}'.trim();
    final due = w.isEmpty ? null : parseWhen(w);
    if (w.isNotEmpty && due == null) return ActionResult(false, 'No entendí la fecha «$w» (usa 18:30, mañana 9:00 o 2026-12-24 10:00)');
    await Hub.instance.tasks.load();
    await Hub.instance.tasks.add({'text': t, 'done': false, if (due != null) 'due': due.millisecondsSinceEpoch});
    return ActionResult(true, 'Tarea añadida: $t${due == null ? '' : ' (${_whenText(due.millisecondsSinceEpoch)})'}');
  }, props: {'text': {'type': 'string'}, 'when': {'type': 'string'}}, required: ['text']),
  _Act('list_tasks', 'Lista las tareas pendientes (con su fecha si la tienen). all=true incluye las hechas.', (a) async {
    await Hub.instance.tasks.load();
    final l = Hub.instance.tasks.items.value.where((t) => a['all'] == true || t['done'] != true).toList()
      ..sort((x, y) => ((x['due'] as num?) ?? 1 << 62).compareTo((y['due'] as num?) ?? 1 << 62));
    return ActionResult(true, l.isEmpty ? 'No hay tareas pendientes' : '${l.length} tareas', {
      'tasks': [for (final t in l.take(50)) {'text': t['text'], 'done': t['done'] == true, if (t['due'] != null) 'when': _whenText((t['due'] as num).toInt())}],
    });
  }, props: {'all': {'type': 'boolean'}}),
  _Act('complete_task', 'Marca una tarea como hecha (por su texto o parte de él).', (a) async {
    await Hub.instance.tasks.load();
    final t = _findTask(a['task']);
    if (t == null) return ActionResult(false, 'No encontré esa tarea pendiente');
    await Hub.instance.tasks.update('${t['id']}', {'done': true, 'doneTs': DateTime.now().millisecondsSinceEpoch});
    return ActionResult(true, 'Hecha: ${t['text']}');
  }, props: {'task': {'type': 'string'}}, required: ['task']),
  _Act('delete_task', 'Borra una tarea de la lista.', (a) async {
    await Hub.instance.tasks.load();
    final t = _findTask(a['task']);
    if (t == null) return ActionResult(false, 'No encontré esa tarea');
    await Hub.instance.tasks.remove('${t['id']}');
    return ActionResult(true, 'Borrada: ${t['text']}');
  }, props: {'task': {'type': 'string'}}, required: ['task']),
  _Act('agenda', 'Agenda: tareas con fecha de hoy y de los próximos días.', (a) async {
    await Hub.instance.tasks.load();
    final days = (_int(a['days']) ?? 7).clamp(1, 60);
    final end = DateTime.now().add(Duration(days: days)).millisecondsSinceEpoch;
    final l = Hub.instance.tasks.items.value.where((t) => t['done'] != true && t['due'] != null && (t['due'] as num) <= end).toList()
      ..sort((x, y) => (x['due'] as num).compareTo(y['due'] as num));
    return ActionResult(true, l.isEmpty ? 'Agenda libre los próximos $days días' : '${l.length} cosas en los próximos $days días',
        {'agenda': [for (final t in l) '${_whenText((t['due'] as num).toInt())} · ${t['text']}']});
  }, props: {'days': {'type': 'integer'}}),
];
