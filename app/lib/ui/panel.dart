import 'dart:async';
import 'package:flutter/material.dart';
import 'app.dart';
import 'day.dart' show CheckDot, HoverRow;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'vis.dart';

/// El detalle de Controles: cómo va la PC, tareas, temporizadores y cuánto se usa Kairo.
class ControlPanel extends StatefulWidget {
  const ControlPanel(this.s, {super.key, this.compact = false});
  final Session s;
  final bool compact;
  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel> {
  Session get s => widget.s;
  Map<String, dynamic>? net, me;
  List<Map<String, dynamic>> timers = [], prov = [], tasks = [];
  List<String> top = [];
  Timer? _t;
  final taskCtl = TextEditingController(), whenCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _live());
  }

  @override
  void dispose() {
    _t?.cancel();
    taskCtl.dispose();
    whenCtl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    if (!s.online) return;
    // Cada bloque por separado: si uno falla o tarda (la red, por ejemplo), los demás se cargan igual.
    Future<void> one(Future<void> Function() f) async {
      try {
        await f();
      } catch (_) {}
      if (mounted) setState(() {});
    }

    unawaited(_live());
    await Future.wait([
      one(() async => tasks = await s.client.ql('task_list', 'tasks')),
      one(() async => prov = await s.client.ql('analytics', 'providers')),
      one(() async => me = await s.client.q('stats_personal')),
    ]);
    await one(() async => top = [for (final x in ((await s.client.q('sys_stats', {'top': true}))['top_memory'] as List? ?? const [])) '$x']);
    await one(() async => net = await s.client.q('net_status'));
  }

  Future<void> _live() async {
    if (!s.online || !Vis.on.value) return;
    try {
      timers = await s.client.ql('timer_list', 'timers');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _act(String name, [Map<String, Object?> args = const {}]) async {
    final r = await s.pc.run(name, args);
    if (mounted) toast(context, r == null ? 'Sin conexión con la PC' : '${r['message']}');
  }

  @override
  Widget build(BuildContext context) {
    final cards = [_live1(context), _tasks(context), _timers(context), _ai(context), _me(context)];
    if (widget.compact) return Column(children: [for (final w in cards) Padding(padding: const EdgeInsets.only(bottom: 14), child: w)]);
    // Dos columnas independientes: una tarjeta corta no deja hueco junto a una larga.
    Widget col(List<Widget> ws) => Expanded(child: Column(children: [for (final w in ws) Padding(padding: const EdgeInsets.only(bottom: 16), child: w)]));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      col([cards[0], cards[2], cards[4]]),
      const SizedBox(width: 16),
      col([cards[1], cards[3]]),
    ]);
  }

  Widget _card(BuildContext context, String title, List<Widget> children, {String? right}) {
    final k = K.of(context);
    return Glass(
      pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: KText(title, style: ts(15, w: FontWeight.w600, c: k.fg, h: 1.3))),
          if (right != null) Text(right, style: ts(13, c: k.mute)),
        ]),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }

  Widget _bar(BuildContext context, String name, double v, String right) {
    final k = K.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(children: [
        Row(children: [Text(tr(name), style: ts(14, c: k.fg)), const Spacer(), Text(right, style: ts(14, c: k.mute))]),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            height: 6,
            color: k.q2,
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: v.clamp(0, 1)),
              duration: Duration(milliseconds: motionOn ? 600 : 0),
              curve: Curves.easeOutCubic,
              builder: (_, x, __) => FractionallySizedBox(widthFactor: x, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(gradient: down(v > .9 ? [k.bad, k.bad] : k.fill)))),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _live1(BuildContext context) => ListenableBuilder(
        listenable: s.pc,
        builder: (context, _) {
          final k = K.of(context), st = s.pc.stats;
          final cpu = (st?['cpu_percent'] as num?)?.toDouble() ?? 0;
          final used = (st?['ram_used_mb'] as num?)?.toDouble() ?? 0, total = (st?['ram_total_mb'] as num?)?.toDouble() ?? 1;
          final up = (st?['uptime_min'] as num?)?.toInt() ?? 0;
          return _card(context, 'Cómo va la PC', right: st == null ? null : 'Encendida ${up ~/ 60} h ${up % 60} min', [
            _bar(context, 'Procesador', cpu / 100, '${cpu.round()} %'),
            _bar(context, 'Memoria', used / total, '${(used / 1024).toStringAsFixed(1).replaceAll('.', ',')} de ${(total / 1024).round()} GB'),
            if (top.isNotEmpty) Text(tr('Lo que más memoria usa: ${top.take(3).join(', ')}'), style: ts(13, c: k.mute)),
            const SizedBox(height: 10),
            Row(children: [
              Dot(net == null ? k.mute : net!['internet'] == true ? k.accent : k.bad),
              const SizedBox(width: 10),
              Expanded(child: Text('${net?['message'] ?? tr('Comprobando la red')}', style: ts(13, c: k.mute))),
              const SizedBox(width: 10),
              Btn('Programas colgados', small: true, onTap: () => _act('list_hung_apps')),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Btn('Equilibrado', small: true, onTap: () => _act('set_power_plan', {'plan': 'equilibrado'})),
              Btn('Máximo rendimiento', small: true, onTap: () => _act('set_power_plan', {'plan': 'alto_rendimiento'})),
              Btn('Ahorro', small: true, onTap: () => _act('set_power_plan', {'plan': 'ahorro'})),
            ]),
          ]);
        },
      );

  Widget _timers(BuildContext context) {
    final k = K.of(context);
    return _card(context, 'Temporizadores', [
      for (final (i, t) in timers.indexed)
        HoverRow(
          last: i == timers.length - 1,
          onDelete: () async {
            await s.client.call('timer_cancel', {'id': t['id']});
            await _live();
          },
          child: Row(children: [Expanded(child: Text('${t['label']}', style: ts(14, c: k.fg))), Text(tr(_left(t['end'] as int?)), style: ts(14, c: k.act))]),
        ),
      if (timers.isNotEmpty) const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (t, c) in const [('5 min', '/temporizador 5'), ('15 min', '/temporizador 15'), ('30 min', '/temporizador 30'), ('Pomodoro 25 y 5', '/pomodoro')]) Btn(t, small: true, onTap: () => _slash(c)),
      ]),
    ]);
  }

  String _left(int? end) {
    if (end == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(end).difference(DateTime.now());
    if (d.isNegative) return '0:00';
    return d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  /// Usa un comando con barra en un chat nuevo, sin gastar IA.
  Future<void> _slash(String cmd) async {
    try {
      final id = await s.client.chatNew();
      s.client.chatSend(id, cmd).listen((e) {
        if (e.type == 'chat_action' && mounted) toast(context, '${e.payload['text']}');
      }, onError: (Object _) {});
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await _live();
      await s.refresh();
      await s.pc.refreshDay();
    } catch (_) {}
  }

  Future<void> _reload() async {
    try {
      tasks = await s.client.ql('task_list', 'tasks');
    } catch (_) {}
    if (mounted) setState(() {});
    await s.pc.refreshDay();
  }

  /// Tareas pendientes (las hechas se ven tachadas un rato y desaparecen al día siguiente).
  Widget _tasks(BuildContext context) {
    final k = K.of(context);
    final today = DateTime.now().subtract(const Duration(hours: 18)).millisecondsSinceEpoch;
    final l = tasks.where((t) => t['done'] != true || ((t['doneTs'] as num?) ?? 0) > today).toList()
      ..sort((a, b) {
        if ((a['done'] == true) != (b['done'] == true)) return a['done'] == true ? 1 : -1;
        return ((a['due'] as num?) ?? 1 << 52).compareTo((b['due'] as num?) ?? 1 << 52);
      });
    return _card(context, 'Tareas', [
      Row(children: [
        Expanded(flex: 3, child: TextField(controller: taskCtl, decoration: InputDecoration(hintText: tr('Nueva tarea')), onSubmitted: (_) => _addTask())),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: TextField(controller: whenCtl, decoration: InputDecoration(hintText: tr('¿Cuándo? 18:30')), onSubmitted: (_) => _addTask())),
        const SizedBox(width: 6),
        IconB(KI.add, tip: 'Añadir', fill: true, onTap: _addTask),
      ]),
      const SizedBox(height: 10),
      if (l.isEmpty) KText('Nada pendiente. También puedes decir «recuérdame mañana a las 9 llamar al banco».', style: ts(13, c: k.mute)),
      for (final (i, t) in l.take(12).indexed)
        HoverRow(
          last: i == l.take(12).length - 1,
          onDelete: () async {
            await s.client.call('task_del', {'id': t['id']});
            await _reload();
          },
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t['text']}', style: ts(14, c: t['done'] == true ? k.mute : k.fg).copyWith(decoration: t['done'] == true ? TextDecoration.lineThrough : null)),
                if (t['due'] != null)
                  Text(tr(hhmmFull((t['due'] as num).toInt())), style: ts(13, c: (t['due'] as num) < DateTime.now().millisecondsSinceEpoch && t['done'] != true ? k.bad : k.mute)),
              ]),
            ),
            if (t['done'] != true)
              CheckDot(key: ValueKey(t['id']), onTap: () async {
                await s.client.call('task_done', {'id': t['id'], 'done': true});
                await _reload();
              }),
          ]),
        ),
    ]);
  }

  Future<void> _addTask() async {
    final t = taskCtl.text.trim();
    if (t.isEmpty) return;
    try {
      await s.client.call('task_add', {'text': t, 'when': whenCtl.text.trim()});
      taskCtl.clear();
      whenCtl.clear();
      await _reload();
    } catch (_) {
      if (mounted) toast(context, 'No entendí la hora: prueba con 18:30 o «mañana a las 9»');
    }
  }

  Widget _ai(BuildContext context) {
    final k = K.of(context);
    final now = DateTime.now();
    String key(DateTime d) => '${d.year}-${d.month}-${d.day}'; // mismo formato que guarda la cadena de IAs
    final days = [for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i))];
    int on(DateTime d) => prov.fold<int>(0, (m, p) => m + (((p['days'] as Map? ?? const {})[key(d)] as num?)?.toInt() ?? 0));
    final sums = [for (final d in days) on(d)];
    final top = sums.fold<int>(1, (a, b) => a > b ? a : b);
    final l = prov.where((p) => p['enabled'] == true && ((p['month'] as num?) ?? 0) > 0).toList()..sort((a, b) => ((b['month'] as num?) ?? 0).compareTo((a['month'] as num?) ?? 0));
    return _card(context, 'Preguntas a las IAs', right: 'Últimos 7 días', [
      SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, d) in days.indexed)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(sums[i] == 0 ? '' : '${sums[i]}', style: ts(12, c: k.mute)),
                const SizedBox(height: 4),
                Container(
                  width: 26,
                  height: 3 + 70 * sums[i] / top,
                  decoration: BoxDecoration(gradient: down(sums[i] == 0 ? [k.q2, k.q2] : i == 6 ? k.ok : k.fill), borderRadius: BorderRadius.circular(6)),
                ),
                const SizedBox(height: 6),
                Text(const ['L', 'M', 'X', 'J', 'V', 'S', 'D'][d.weekday - 1], style: ts(12, c: i == 6 ? k.act : k.mute)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      for (final p in l)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text('${p['name']}', style: ts(14, w: FontWeight.w500, c: k.fg))),
            Text(tr('${p['month']} este mes${((p['avgMs'] as num?) ?? 0) > 0 ? ', ${((p['avgMs'] as num) / 1000).toStringAsFixed(1).replaceAll('.', ',')} s' : ''}'), style: ts(13, c: k.mute)),
          ]),
        ),
      if (l.isEmpty) KText('Todavía no has preguntado nada', style: ts(13, c: k.mute)),
    ]);
  }

  Widget _me(BuildContext context) {
    final k = K.of(context), m = me;
    if (m == null) return const SizedBox.shrink();
    final hours = [for (final h in (m['hours'] as List? ?? const [])) (h as num).toInt()];
    final maxH = hours.fold<int>(1, (a, b) => a > b ? a : b);
    Widget big(String v, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: ts(21, w: FontWeight.w600, c: k.fg, ls: -.42)),
            KText(l, style: ts(13, c: k.mute)),
          ]),
        );
    return _card(context, 'Cómo usas Kairo', right: m['peakHour'] == null ? null : 'Sobre todo a las ${m['peakHour']}:00', [
      Row(children: [
        big('${m['orders']}', 'órdenes'),
        big('${m['streak']}', 'días seguidos'),
        big(m['okRate'] == null ? '—' : '${m['okRate']} %', 'salió bien'),
      ]),
      const SizedBox(height: 16),
      SizedBox(
        height: 46,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var h = 0; h < hours.length; h++)
            Expanded(
              child: Tooltip(
                message: '$h:00, ${hours[h]}',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  height: 4 + 42 * hours[h] / maxH,
                  decoration: BoxDecoration(gradient: down(h == m['peakHour'] ? k.ok : [k.q2, k.q2]), borderRadius: BorderRadius.circular(3)),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      for (final t in (m['top'] as List? ?? const []).take(5))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [Expanded(child: Text(_actName('${(t as Map)['name']}'), style: ts(14, c: k.fg))), Text('${t['n']}', style: ts(13, c: k.mute))]),
        ),
    ]);
  }

  /// «set_volume» → «Cambiar el volumen».
  static String _actName(String n) =>
      const {
        'set_volume': 'Cambiar el volumen', 'open_app': 'Abrir programas', 'open_url': 'Abrir webs', 'media_control': 'Controlar la música', 'get_system_stats': 'Mirar cómo va la PC',
        'spotify_play': 'Poner música', 'add_note': 'Apuntar notas', 'add_task': 'Apuntar tareas', 'lock_screen': 'Bloquear la PC', 'get_weather': 'Mirar el tiempo', 'focus_mode': 'Concentración',
        'list_files': 'Mirar carpetas', 'read_file': 'Leer archivos', 'read_document': 'Leer documentos', 'set_app_volume': 'Volumen de un programa', 'screen_read': 'Leer la pantalla',
        'start_timer': 'Temporizadores', 'power_action': 'Apagar o suspender', 'get_disk_usage': 'Mirar el disco', 'open_folder': 'Abrir carpetas', 'remember': 'Recordar cosas',
        'set_brightness': 'Cambiar el brillo', 'get_volume': 'Mirar el volumen', 'open_installed_app': 'Abrir programas', 'play_similar': 'Poner algo parecido',
        'screen_type': 'Escribir en ventanas', 'screen_click': 'Pulsar botones', 'list_notes': 'Mirar las notas', 'list_tasks': 'Mirar las tareas', 'get_now_playing': 'Mirar qué suena', 'find_files': 'Buscar archivos',
      }[n] ??
      n.replaceAll('_', ' ');
}
