part of 'host.dart';

Map<String, Object?>? _dayWeather;

/// Resumen del día: una sola ficha que se rehace sola (no es un chat, no se acumula y no gasta IA).
extension _Daily on HostServer {
  Future<Map<String, Object?>> _dailyGet() async {
    final hub = Hub.instance, n = DateTime.now();
    await hub.tasks.load();
    await hub.notes.load();
    final end = DateTime(n.year, n.month, n.day + 1).millisecondsSinceEpoch;
    final start = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
    var weather = '', pc = '';
    if (HostSettings.instance.get<String>('city').isNotEmpty) {
      final r = await Actions.run('get_weather', {});
      if (r.ok) weather = r.label;
    }
    try {
      pc = '${(await SysInfo.instance.snapshot())['message']}';
      final d = await _systemDisk();
      if (d != null) pc += ' · ${d.$1.toStringAsFixed(0)} GB libres de ${d.$2.toStringAsFixed(0)}';
    } catch (_) {}
    final tasks = [
      for (final t in hub.tasks.items.value)
        if ((t['done'] != true && (t['due'] == null || (t['due'] as num) < end)) || (t['done'] == true && ((t['doneTs'] as num?) ?? 0) >= start)) t
    ]..sort((a, b) => ((a['due'] as num?) ?? end).compareTo((b['due'] as num?) ?? end));
    return {
      'day': n.toIso8601String().substring(0, 10),
      'ts': n.millisecondsSinceEpoch,
      'weather': weather,
      'pc': pc,
      'tasks': tasks.take(20).toList(),
      'notes': [for (final x in hub.notes.items.value.reversed.take(5)) '${x['text']}'],
      'scheduled': [for (final t in schedule.tasks.value) if (t['enabled'] == true) '${t['time']} · ${t['text']}'],
    };
  }

  /// «El día»: lo que ya pasó (conversaciones y órdenes del móvil), lo que viene y los datos de la derecha.
  Future<Map<String, Object?>> _dayGet() async {
    final hub = Hub.instance, st = HostSettings.instance, n = DateTime.now();
    await hub.tasks.load();
    await hub.notes.load();
    final undo = lastUndoTs;
    final log = actionLog.recent.value;
    Map<String, Object?>? undoable;
    if (undo != null) {
      for (final e in log) {
        if (e['ok'] == true && ((e['ts'] as num) - undo).abs() < 4000 && e['action'] != 'undo_last') undoable = e;
      }
    }
    final past = <Map<String, Object?>>[
      for (final c in await chats.list())
        if (c['archived'] != true && (c['n'] as int? ?? 0) > 0)
          {'ts': c['updated'], 'kind': 'chat', 'id': c['id'], 'title': c['title'], 'sub': c['last'], 'acts': c['acts'], 'pinned': c['pinned'], if (c['incognito'] == true) 'incognito': true,
            if (undoable != null && undoable['chatId'] == c['id']) 'undo': true},
    ];
    // Órdenes sueltas de los móviles (botones): una por acción aunque se repita seguida.
    Map<String, Object?>? prev;
    for (final e in log) {
      if ('${e['chatId'] ?? ''}'.isNotEmpty || e['device'] == 'Esta PC' || '${e['device'] ?? ''}'.isEmpty) continue;
      final item = {
        'ts': e['ts'], 'kind': 'act', 'id': '${e['ts']}', 'title': '${e['args']}',
        'sub': e['ok'] == true ? 'Desde ${e['device']}' : '${e['message']}', if (identical(e, undoable)) 'undo': true,
      };
      if (prev != null && prev['a'] == e['action'] && (e['ts'] as num) - (prev['ts'] as num) < 900000) past.removeLast();
      past.add(item);
      prev = {'a': e['action'], 'ts': e['ts']};
    }
    past.sort((a, b) => (a['ts'] as num).compareTo(b['ts'] as num));

    final next = <Map<String, Object?>>[];
    int at(String hm, [int plus = 0]) {
      final p = hm.split(':');
      return DateTime(n.year, n.month, n.day + plus, int.tryParse(p[0]) ?? 0, int.tryParse(p.last) ?? 0).millisecondsSinceEpoch;
    }

    final now = n.millisecondsSinceEpoch;
    final f = Actions.focusUntil;
    if (f != null && f.isAfter(n)) next.add({'ts': f.millisecondsSinceEpoch, 'kind': 'focus', 'title': 'Termina la concentración', 'sub': 'Vuelven los avisos'});
    for (final t in hub.timers.value) {
      next.add({'ts': t['end'], 'kind': 'timer', 'id': t['id'], 'title': t['label'], 'sub': ''});
    }
    for (final t in hub.tasks.items.value) {
      if (t['done'] == true) continue;
      next.add({'ts': t['due'], 'kind': 'task', 'id': t['id'], 'title': t['text'], 'sub': ''});
    }
    for (final t in schedule.tasks.value) {
      var ts = at('${t['time']}');
      if (ts <= now) ts = at('${t['time']}', 1);
      if (t['repeat'] == 'weekdays') {
        while (DateTime.fromMillisecondsSinceEpoch(ts).weekday > 5) {
          ts += 86400000;
        }
      }
      if (t['repeat'] == 'once' && t['enabled'] != true) continue;
      next.add({'ts': ts, 'kind': 'sched', 'id': t['id'], 'title': t['text'], 'on': t['enabled'] == true,
        'sub': switch (t['repeat']) { 'daily' => 'Cada día', 'weekdays' => 'De lunes a viernes', _ => 'Una vez' }});
    }
    void own(String hm, String kind, String title, String sub, bool on) {
      if (hm.isEmpty) return;
      final ts = at(hm);
      next.add({'ts': ts > now ? ts : at(hm, 1), 'kind': kind, 'id': kind, 'title': title, 'sub': sub, 'on': on});
    }

    if (st.get<bool>('dailySummary')) own('21:30', 'summary', 'Resumen del día', 'Kairo lo prepara solo', true);
    own(st.get<String>('bedtime'), 'bedtime', 'Hora de dormir', 'Te avisa para que descanses', true);
    if (st.get<bool>('nightOff')) own(st.get<String>('nightOffAt'), 'nightOff', 'Apagar la PC', 'Solo si nadie la usa', true);
    next.sort((a, b) => ((a['ts'] as num?) ?? 1 << 52).compareTo((b['ts'] as num?) ?? 1 << 52));

    // El clima se pide como mucho cada 20 minutos.
    final city = st.get<String>('city');
    if (city.isNotEmpty && (_dayWeather == null || _dayWeather!['q'] != city || now - (_dayWeather!['at'] as int) > 1200000)) {
      unawaited(() async {
        final r = await Actions.run('get_weather', {});
        if (r.ok) _dayWeather = {...r.data, 'q': city, 'at': DateTime.now().millisecondsSinceEpoch};
      }().catchError((Object _) {}));
    }
    (double, double)? d;
    try {
      d = await _systemDisk();
    } catch (_) {}
    return {
      'now': now,
      'past': past.length > 80 ? past.sublist(past.length - 80) : past,
      'next': next,
      'notes': [for (final x in hub.notes.items.value.reversed.take(30)) {'id': x['id'], 'text': x['text']}],
      'weather': city.isEmpty ? null : _dayWeather,
      'city': city,
      'disk': d?.$1.round(),
      if (f != null && f.isAfter(n)) 'focus': f.millisecondsSinceEpoch,
    };
  }

  /// Aviso una vez al día: el resumen se abre desde «Resumen de hoy».
  Future<void> _morning() async {
    final st = HostSettings.instance;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (!st.get<bool>('morning') || st.get<String>('morningDay') == today) return;
    await st.set('morningDay', today);
    _notice('☀ Tu resumen de hoy está listo: ábrelo en «Resumen de hoy»');
  }
}
