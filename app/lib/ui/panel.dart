import 'dart:async';
import 'package:flutter/material.dart';
import 'app.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Panel de control: estado en vivo, mando a distancia, modos/recetas, temporizadores, notas y analítica.
class ControlPanel extends StatefulWidget {
  const ControlPanel(this.s, {super.key, this.compact = false});
  final Session s;
  final bool compact;
  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel> {
  Session get s => widget.s;
  Map<String, dynamic>? stats, net, me;
  List<Map<String, dynamic>> recipes = [], timers = [], notes = [], outputs = [], prov = [];
  double vol = 50;
  bool volLoaded = false;
  Timer? _t;
  final noteCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _live());
  }

  @override
  void dispose() {
    _t?.cancel();
    noteCtl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await _live();
    if (!s.online) return;
    try {
      recipes = await s.client.ql('recipe_list', 'recipes');
      notes = await s.client.ql('note_list', 'notes');
      final o = await s.client.q('action_run', {'name': 'list_audio_outputs'});
      outputs = [for (final x in (o['outputs'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      final v = await s.client.q('action_run', {'name': 'get_volume'});
      final m = RegExp(r'(\d+)').firstMatch('${v['message']}');
      if (m != null) {
        vol = double.parse(m.group(1)!).clamp(0, 100);
        volLoaded = true;
      }
      net = await s.client.q('net_status');
      prov = await s.client.ql('analytics', 'providers');
      me = await s.client.q('stats_personal');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _live() async {
    if (!s.online) {
      if (mounted) setState(() {});
      return;
    }
    try {
      final first = stats == null;
      final n = await s.client.q('sys_stats', {'top': first});
      // La lista de programas solo se pide la primera vez (cuesta un PowerShell); luego se conserva.
      if (!first && stats?['top_memory'] != null) n['top_memory'] = stats!['top_memory'];
      stats = n;
      timers = await s.client.ql('timer_list', 'timers');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _act(String name, [Map<String, Object?> args = const {}]) async {
    try {
      final r = await s.client.q('action_run', {'name': name, 'args': args});
      if (mounted) toast(context, '${r['ok'] == true ? '✓' : '✗'} ${r['message']}');
    } catch (_) {
      if (mounted) toast(context, 'Sin conexión con la PC');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!s.online) return const Empty(KI.cloudOff, 'La PC no está conectada', sub: 'El panel necesita la PC encendida');
    final wide = MediaQuery.sizeOf(context).width > 900 && !widget.compact;
    final cards = <Widget>[_liveCard(context), _remote(context), _modes(context), _timers(context), _notes(context), _ai(context), _me(context)];
    return ListView(
      padding: EdgeInsets.all(wide ? 28 : 16),
      children: [
        if (wide) ...[
          KText('// panel', style: mono(context, 12, col: K.of(context).accent)),
          const SizedBox(height: 6),
          KText('Panel de control', style: display(context, 28)),
          const SizedBox(height: 20),
        ],
        if (wide)
          LayoutBuilder(
            builder: (_, c) => Wrap(spacing: 16, runSpacing: 16, children: [for (final w in cards) SizedBox(width: (c.maxWidth - 16) / 2, child: w)]),
          )
        else
          for (final w in cards) Padding(padding: const EdgeInsets.only(bottom: 14), child: w),
      ],
    );
  }

  Widget _card(BuildContext context, String title, KIconData icon, List<Widget> children, {Widget? action}) {
    final k = K.of(context);
    return Panel(
      pad: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          KIcon(icon, size: 17, color: k.accent),
          const SizedBox(width: 9),
          Expanded(child: Text(tr(title), style: display(context, 15, w: FontWeight.w600))),
          ?action,
        ]),
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  Widget _bar(BuildContext context, String label, double v, String right) {
    final k = K.of(context);
    final col = v > .85 ? k.accent : (v > .65 ? k.amber : k.green);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Text(label, style: dim(context, 12.5)), const Spacer(), Text(right, style: mono(context, 11.5, col: k.fg))]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: v.clamp(0, 1)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, x, __) => LinearProgressIndicator(value: x, minHeight: 6, color: col, backgroundColor: k.s2),
          ),
        ),
      ]),
    );
  }

  Widget _liveCard(BuildContext context) {
    final k = K.of(context);
    final st = stats;
    final cpu = (st?['cpu_percent'] as num?)?.toDouble() ?? 0;
    final used = (st?['ram_used_mb'] as num?)?.toDouble() ?? 0, total = (st?['ram_total_mb'] as num?)?.toDouble() ?? 1;
    final up = (st?['uptime_min'] as num?)?.toInt() ?? 0;
    return _card(context, 'Monitor en vivo', KI.gauge, [
      if (st == null) const LinearProgressIndicator(minHeight: 2) else ...[
        _bar(context, 'CPU', cpu / 100, '${cpu.round()} %'),
        _bar(context, 'Memoria', used / total, '${(used / 1024).toStringAsFixed(1)} / ${(total / 1024).toStringAsFixed(0)} GB'),
        KText('Encendida ${up ~/ 60} h ${up % 60} min', style: mono(context, 11, col: k.mute)),
        const SizedBox(height: 8),
        KText('Más memoria: ${(st['top_memory'] as List? ?? const []).take(3).join(' · ')}', style: dim(context, 12)),
      ],
      const Divider(height: 22),
      Row(children: [
        Dot(net?['internet'] == true ? k.green : k.accent),
        const SizedBox(width: 8),
        Expanded(child: KText('${net?['message'] ?? 'Comprobando red…'}', style: dim(context, 12))),
        IconB(KI.refresh, tip: 'Comprobar red', size: 28, onTap: () async {
          net = await s.client.q('net_status');
          if (mounted) setState(() {});
        }),
      ]),
      const SizedBox(height: 6),
      Btn('Programas colgados', icon: KI.warning, small: true, kind: BtnKind.ghost, onTap: () => _act('list_hung_apps')),
    ]);
  }

  Widget _remote(BuildContext context) {
    final k = K.of(context);
    return _card(context, 'Mando a distancia', KI.remote, [
      Row(children: [
        KIcon(KI.volume, size: 18, color: k.dim),
        Expanded(
          child: Slider(
            value: vol,
            max: 100,
            divisions: 20,
            label: '${vol.round()} %',
            onChanged: volLoaded ? (v) => setState(() => vol = v) : null,
            onChangeEnd: (v) => _act('set_volume', {'percent': v.round()}),
          ),
        ),
        SizedBox(width: 40, child: KText('${vol.round()}%', style: mono(context, 12, col: k.fg))),
      ]),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        _round(context, KI.arrowBack, 'Anterior', () => _act('media_control', {'action': 'previous'})),
        _round(context, KI.play, 'Reproducir / pausa', () => _act('media_control', {'action': 'play_pause'}), big: true),
        _round(context, KI.chevronRight, 'Siguiente', () => _act('media_control', {'action': 'next'})),
        _round(context, KI.minus, 'Silenciar', () {
          setState(() => vol = 0);
          _act('set_volume', {'percent': 0});
        }),
      ]),
      const SizedBox(height: 12),
      if (outputs.isNotEmpty) ...[
        KText('Salida de audio', style: label(context)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in outputs)
            ChoiceChip(
              label: KText('${o['name']}'.replaceAll(RegExp(r'\s*\(.*\)'), ''), style: body(context, 12)),
              selected: o['default'] == true,
              showCheckmark: false,
              selectedColor: k.accentSoft,
              side: BorderSide(color: o['default'] == true ? k.accent : k.line),
              onSelected: (_) async {
                await _act('set_audio_output', {'name': '${o['name']}'});
                await _loadAll();
              },
            ),
        ]),
        const SizedBox(height: 10),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        Btn('Brillo 30 %', icon: KI.moon, small: true, onTap: () => _act('set_brightness', {'percent': 30})),
        Btn('Brillo 80 %', icon: KI.sun, small: true, onTap: () => _act('set_brightness', {'percent': 80})),
        Btn('Luz nocturna', icon: KI.moon, small: true, kind: BtnKind.ghost, onTap: () => _act('open_night_light')),
        Btn('Alto rendimiento', icon: KI.bolt, small: true, kind: BtnKind.ghost, onTap: () => _act('set_power_plan', {'plan': 'alto_rendimiento'})),
        Btn('Equilibrado', icon: KI.battery, small: true, kind: BtnKind.ghost, onTap: () => _act('set_power_plan', {'plan': 'equilibrado'})),
      ]),
    ]);
  }

  Widget _round(BuildContext context, KIconData i, String tip, VoidCallback f, {bool big = false}) {
    final k = K.of(context);
    return Tooltip(
      message: tip,
      child: Material(
        color: big ? k.accent : k.s2,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: f,
          child: SizedBox.square(dimension: big ? 52 : 42, child: KIcon(i, size: big ? 22 : 18, color: big ? Colors.white : k.fg)),
        ),
      ),
    );
  }

  Widget _modes(BuildContext context) {
    return _card(context, 'Modos y recetas', KI.bolt, [
      if (recipes.isEmpty) KText('Sin recetas', style: dim(context, 12.5)),
      for (final r in recipes)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                KText('${r['name']}', style: body(context, 13.5, w: FontWeight.w600)),
                Text((r['steps'] as List).join(' → '), maxLines: 1, overflow: TextOverflow.ellipsis, style: dim(context, 11.5)),
              ]),
            ),
            IconB(KI.pencil, tip: 'Editar', size: 30, onTap: () => _editRecipe(r)),
            Btn('Ejecutar', icon: KI.play, small: true, kind: BtnKind.primary, onTap: () async {
              try {
                final x = await s.client.q('recipe_run', {'name': '${r['name']}'});
                if (mounted) toast(context, '${x['text']}');
                await s.refresh();
              } catch (_) {}
            }),
          ]),
        ),
    ], action: IconB(KI.add, tip: 'Nueva receta', size: 28, onTap: () => _editRecipe(null)));
  }

  Future<void> _editRecipe(Map<String, dynamic>? r) async {
    final name = TextEditingController(text: '${r?['name'] ?? ''}');
    final steps = TextEditingController(text: r == null ? '' : (r['steps'] as List).join('\n'));
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(r == null ? 'Nueva receta' : 'Editar receta'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: name, maxLength: 40, decoration: InputDecoration(labelText: tr('Nombre (p. ej. Noche de juegos)'))),
            const SizedBox(height: 8),
            TextField(controller: steps, minLines: 4, maxLines: 10, decoration: InputDecoration(labelText: tr('Un paso por línea, como se lo dirías a Kairo'))),
            const SizedBox(height: 8),
            KText('Cada paso respeta los permisos: lo delicado pide confirmación. También puedes decir en un chat «ejecuta la receta …».', style: dim(ctx, 12)),
          ]),
        ),
        actions: [
          if (r != null) Btn('Borrar', kind: BtnKind.danger, onTap: () => Navigator.pop(ctx, 'del')),
          Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx)),
          Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, 'save')),
        ],
      ),
    );
    try {
      if (res == 'del') await s.client.call('recipe_del', {'id': r!['id']});
      if (res == 'save') {
        await s.client.call('recipe_save', {
          'id': ?r?['id'],
          'name': name.text.trim(),
          'steps': steps.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        });
      }
    } catch (_) {
      if (mounted) toast(context, 'Receta no válida (nombre y entre 1 y 12 pasos)');
    }
    name.dispose();
    steps.dispose();
    await _loadAll();
  }

  Widget _timers(BuildContext context) {
    final k = K.of(context);
    return _card(context, 'Temporizadores y avisos', KI.clock, [
      if (timers.isEmpty) KText('Nada en marcha', style: dim(context, 12.5)),
      for (final t in timers)
        Row(children: [
          Expanded(child: KText('${t['label']}', style: body(context, 13))),
          Text(_left(t['end'] as int?), style: mono(context, 12, col: k.amber)),
          IconB(KI.close, tip: 'Cancelar', size: 28, onTap: () async {
            await s.client.call('timer_cancel', {'id': t['id']});
            await _live();
          }),
        ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Btn('Pomodoro 25/5', icon: KI.clock, small: true, onTap: () => _slash('/pomodoro')),
        Btn('5 min', small: true, kind: BtnKind.ghost, onTap: () => _slash('/temporizador 5')),
        Btn('15 min', small: true, kind: BtnKind.ghost, onTap: () => _slash('/temporizador 15')),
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
    } catch (_) {}
  }

  Widget _notes(BuildContext context) {
    final k = K.of(context);
    return _card(context, 'Notas rápidas', KI.note, [
      Row(children: [
        Expanded(child: TextField(controller: noteCtl, decoration: InputDecoration(hintText: tr('Anota algo…')), onSubmitted: (_) => _addNote())),
        const SizedBox(width: 8),
        IconB(KI.add, tip: 'Guardar nota', onTap: _addNote),
      ]),
      const SizedBox(height: 8),
      if (notes.isEmpty) KText('Sin notas. También: «anota …» en un chat o /nota texto', style: dim(context, 12)),
      for (final n in notes.reversed.take(8))
        Row(children: [
          Container(width: 4, height: 4, margin: const EdgeInsets.only(right: 10), decoration: BoxDecoration(color: k.accent, shape: BoxShape.circle)),
          Expanded(child: KText('${n['text']}', style: body(context, 13))),
          IconB(KI.trash, tip: 'Borrar', size: 28, onTap: () async {
            await s.client.call('note_del', {'id': n['id']});
            notes = await s.client.ql('note_list', 'notes');
            if (mounted) setState(() {});
          }),
        ]),
    ]);
  }

  Future<void> _addNote() async {
    final t = noteCtl.text.trim();
    if (t.isEmpty) return;
    try {
      await s.client.call('note_add', {'text': t});
      noteCtl.clear();
      notes = await s.client.ql('note_list', 'notes');
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Widget _ai(BuildContext context) {
    final k = K.of(context);
    final act = prov.where((p) => p['enabled'] == true).toList();
    final maxDay = act.fold<int>(1, (m, p) => [m, ...(p['days'] as Map? ?? const {}).values.map((e) => (e as num).toInt())].reduce((a, b) => a > b ? a : b));
    final now = DateTime.now();
    String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final days = [for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i))];
    final palette = [k.accent, k.blue, k.green, k.amber, k.dim];
    return _card(context, 'Consumo y analítica de IAs', KI.sparkle, [
      if (act.isEmpty) KText('Sin datos todavía', style: dim(context, 12.5)),
      SizedBox(
        height: 90,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in days)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < act.length; i++)
                      Container(
                        width: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        height: 70 * (((act[i]['days'] as Map? ?? const {})[key(d)] as num?)?.toDouble() ?? 0) / maxDay,
                        decoration: BoxDecoration(color: palette[i % palette.length], borderRadius: BorderRadius.circular(2)),
                      ),
                  ]),
                ),
                const SizedBox(height: 4),
                Text(const ['L', 'M', 'X', 'J', 'V', 'S', 'D'][d.weekday - 1], style: mono(context, 9.5, col: k.mute)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < act.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: palette[i % palette.length], borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Expanded(child: KText('${act[i]['name']}', style: body(context, 12.5, w: FontWeight.w600))),
            KText('hoy ${act[i]['today']} · mes ${act[i]['month']} · ${act[i]['avgMs'] == 0 ? '—' : '${act[i]['avgMs']} ms'} · fallos ${act[i]['fails']}',
                style: mono(context, 10.5, col: k.dim)),
          ]),
        ),
      KText('Cuentas de Kairo; los límites reales los fija cada proveedor.', style: dim(context, 11)),
    ]);
  }

  Widget _me(BuildContext context) {
    final k = K.of(context);
    final m = me;
    if (m == null) return _card(context, 'Tus estadísticas', KI.gauge, [const LinearProgressIndicator(minHeight: 2)]);
    final hours = [for (final h in (m['hours'] as List? ?? const [])) (h as num).toInt()];
    final maxH = hours.isEmpty ? 1 : hours.reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);
    Widget big(String v, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: display(context, 24)),
            KText(l, style: dim(context, 11.5)),
          ]),
        );
    return _card(context, 'Tus estadísticas', KI.gauge, [
      Row(children: [
        big('${m['orders']}', 'órdenes'),
        big('${m['streak']} d', 'racha'),
        big('${m['okRate'] ?? '—'}${m['okRate'] == null ? '' : ' %'}', 'acciones con éxito'),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        height: 46,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var h = 0; h < hours.length; h++)
            Expanded(
              child: Tooltip(
                message: '$h:00 · ${hours[h]}',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: 4 + 42 * hours[h] / maxH,
                  decoration: BoxDecoration(color: h == m['peakHour'] ? k.accent : k.line2, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Text(m['peakHour'] == null ? '' : '${tr('Hora más activa')}: ${m['peakHour']}:00', style: mono(context, 10.5, col: k.mute)),
      const SizedBox(height: 10),
      for (final t in (m['top'] as List? ?? const []).take(5))
        Row(children: [
          Expanded(child: Text('${t['name']}', style: mono(context, 11.5, col: k.fg))),
          Text('${t['n']}', style: mono(context, 11.5, col: k.dim)),
        ]),
    ]);
  }
}
