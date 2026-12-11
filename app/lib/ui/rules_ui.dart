import 'package:flutter/material.dart';
import 'app.dart' show Session;
import 'day.dart' show Fade, askText;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'pc.dart';
import '../net/host.dart' show ruleTriggers, ruleThens;

/// Reglas: «cuando pase esto, haz aquello», escritas como frases. Cada palabra marcada se puede cambiar.
/// Debajo, «A su hora»: lo que Kairo hace solo a una hora fija.
class RulesPage extends StatelessWidget {
  const RulesPage(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 80).clamp(500.0, 1000.0);
        final m = (c.maxWidth - w) / 2;
        return Fade(from: 56, child: ListView(padding: EdgeInsets.fromLTRB(m, 96, m, 40), children: [RulesSection(s)]));
      });
}

class RulesSection extends StatefulWidget {
  const RulesSection(this.s, {super.key, this.compact = false});
  final Session s;
  final bool compact; // móvil
  @override
  State<RulesSection> createState() => _RulesSectionState();
}

const _hints = {
  'app_open': 'Nombre del programa (por ejemplo, chrome)',
  'new_file': 'downloads, documents o desktop; con filtro, downloads:.pdf',
  'idle': 'Minutos sin tocar teclado ni ratón (por ejemplo, 30)',
};

/// Plantillas listas para usar.
const _templates = <(String, Map<String, String>)>[
  ('Avisarme cuando termine una descarga', {'trigger': 'new_file', 'arg': 'downloads', 'then': 'notify', 'value': 'Descarga terminada: {file}'}),
  ('Avisarme cuando termine un trabajo pesado', {'trigger': 'cpu_calm', 'arg': '', 'then': 'notify', 'value': 'La PC terminó el trabajo pesado'}),
  ('Avisarme si alguien desbloquea la PC', {'trigger': 'unlock', 'arg': '', 'then': 'notify', 'value': 'Se desbloqueó la PC'}),
  ('Bajar el volumen al 20 % si no uso la PC en 30 minutos', {'trigger': 'idle', 'arg': '30', 'then': 'order', 'value': 'Pon el volumen al 20 %'}),
];

const _folders = [('downloads', 'Descargas'), ('documents', 'Documentos'), ('desktop', 'el Escritorio')];
const _kinds = [('', 'un archivo'), ('.pdf', 'un PDF'), ('.docx', 'un Word'), ('.xlsx', 'un Excel'), ('.zip', 'un ZIP'), ('.jpg', 'una foto'), ('.exe', 'un instalador'), ('.mp4', 'un vídeo')];

class _RulesSectionState extends State<RulesSection> {
  Session get s => widget.s;
  List<Map<String, dynamic>> rules = [], sched = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await s.client.q('rules_list');
      rules = [for (final x in (r['rules'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    } catch (_) {}
    try {
      sched = await s.client.schedList();
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save(Map<String, dynamic> r, {bool say = true}) async {
    try {
      await s.client.q('rules_save', {'rule': r});
      await _load();
      if (mounted && say) toast(context, 'Regla guardada');
    } catch (_) {
      if (mounted) toast(context, 'Falta algo en la regla: revisa los campos');
    }
  }

  // ─────────────── La frase ───────────────

  Widget _tk(String t, VoidCallback on, bool act) {
    final k = K.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: act ? k.accentSoft : k.q,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: on,
          child: Container(
            constraints: BoxConstraints(minHeight: 32, maxWidth: widget.compact ? 250 : 420),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(tr(t), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(widget.compact ? 15 : 17, w: FontWeight.w500, c: act ? k.act : k.mute))),
          ),
        ),
      ),
    );
  }

  /// Menú pegado a la palabra pulsada.
  Widget _tkMenu(String t, List<(String, String)> items, ValueChanged<String> on, bool act) => Builder(
        builder: (bc) => _tk(t, () async {
          final b = bc.findRenderObject() as RenderBox, o = Overlay.of(bc).context.findRenderObject() as RenderBox;
          final p = b.localToGlobal(Offset(0, b.size.height + 4), ancestor: o);
          final v = await showMenu<String>(
            context: bc,
            position: RelativeRect.fromLTRB(p.dx, p.dy, o.size.width - p.dx - 10, 0),
            items: [for (final i in items) PopupMenuItem(value: i.$1, height: 36, child: Text(tr(i.$2), style: ts(14, c: K.of(context).fg)))],
          );
          if (v != null) on(v);
        }, act),
      );

  List<Widget> _phrase(Map<String, dynamic> r) {
    final on = r['enabled'] == true, arg = '${r['arg'] ?? ''}', val = '${r['value']}';
    Widget w(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(tr(t), style: ts(widget.compact ? 15 : 17, c: on ? K.of(context).fg : K.of(context).mute)));
    void set(Map<String, Object?> x) => _save({...r, ...x, 'name': ''}, say: false);
    Future<void> ask(String title, String key, String initial, String hint) async {
      final v = await askText(context, title, initial: initial, hint: hint, max: key == 'arg' ? 100 : 500);
      if (v != null && v.isNotEmpty) set({key: v});
    }

    final trig = '${r['trigger']}';
    final parts = arg.split(':'), folder = parts.first, kind = parts.length > 1 ? parts.last : '';
    final head = switch (trig) {
      'new_file' => [
          w('Cuando llegue'),
          _tkMenu(_kinds.where((x) => x.$1 == kind).firstOrNull?.$2 ?? 'algo con «$kind»', _kinds, (v) => set({'arg': v.isEmpty ? folder : '$folder:$v'}), on),
          w('a'),
          _tkMenu(_folders.where((x) => x.$1 == folder).firstOrNull?.$2 ?? folder, _folders, (v) => set({'arg': kind.isEmpty ? v : '$v:$kind'}), on),
        ],
      'app_open' => [w('Al abrir'), _tk(arg, () => ask('¿Qué programa?', 'arg', arg, _hints['app_open']!), on)],
      'idle' => [w('Si paso'), _tkMenu('$arg min', [for (final m in const ['5', '10', '15', '30', '60', '120']) (m, '$m min')], (v) => set({'arg': v}), on), w('sin usar la PC')],
      'unlock' => [w('Al'), _tk('desbloquear la PC', () => _edit(r), on)],
      'net_back' => [w('Cuando'), _tk('vuelva internet', () => _edit(r), on)],
      'cpu_calm' => [w('Cuando termine'), _tk('un trabajo pesado', () => _edit(r), on)],
      'phone_on' => [w('Cuando se conecte'), _tk('mi móvil', () => _edit(r), on)],
      _ => [w('${ruleTriggers[trig] ?? trig}')],
    };
    final tail = switch ('${r['then']}') {
      'recipe' => [w('pon el modo'), _tkMenu(val, [for (final x in s.pc.recipes) ('${x['name']}', '${x['name']}')], (v) => set({'value': v}), on)],
      'order' => [_tk(val.isEmpty ? '…' : val[0].toLowerCase() + val.substring(1), () => ask('¿Qué tiene que hacer?', 'value', val, 'Por ejemplo: pon el volumen al 30 %'), on)],
      _ => [_tk('avísame en el móvil', () => ask('¿Qué dice el aviso?', 'value', val, 'Texto del aviso ({file} es el archivo)'), on)],
    };
    return [...head, if (trig == 'app_open' || trig == 'idle') const SizedBox(width: 2), ...tail];
  }

  KIconData _icon(Map<String, dynamic> r) => switch (r['trigger']) {
        'new_file' => KI.download,
        'app_open' => KI.desktop,
        'unlock' => KI.lock,
        'net_back' => KI.network,
        'cpu_calm' => KI.gauge,
        'idle' => KI.clock,
        'phone_on' => KI.phone,
        _ => KI.bolt,
      };

  Widget _rule(Map<String, dynamic> r, bool last) {
    final k = K.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 70),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: last ? Colors.transparent : k.line))),
      child: Row(children: [
        if (!widget.compact) ...[KIcon(_icon(r), size: 22, color: k.mute), const SizedBox(width: 18)],
        Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 3, runSpacing: 4, children: _phrase(r))),
        const SizedBox(width: 10),
        PopupMenuButton<String>(
          tooltip: '',
          borderRadius: BorderRadius.circular(14),
          position: PopupMenuPosition.under,
          onSelected: (v) async {
            if (v == 'edit') return _edit(r);
            try {
              await s.client.call('rules_delete', {'id': r['id']});
            } catch (_) {}
            await _load();
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', height: 36, child: KText('Cambiar entera', style: ts(14, c: k.fg))),
            PopupMenuItem(value: 'del', height: 36, child: KText('Borrar', style: ts(14, c: k.bad))),
          ],
          child: SizedBox(width: 28, height: 28, child: KIcon(KI.more, size: 18, color: k.mute)),
        ),
        const SizedBox(width: 8),
        KSw(value: r['enabled'] == true, onChanged: (v) => _save({...r, 'enabled': v}, say: false)),
      ]),
    );
  }

  Future<void> _edit([Map<String, dynamic>? base]) async {
    final r = <String, dynamic>{'trigger': 'new_file', 'arg': 'downloads', 'then': 'notify', 'value': '', 'name': '', ...?base};
    final arg = TextEditingController(text: '${r['arg'] ?? ''}');
    final val = TextEditingController(text: '${r['value'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => KDialog(
          title: KText(base?['id'] == null ? 'Nueva regla' : 'Cambiar la regla'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              KText('Cuando pase esto', style: label(ctx)),
              const SizedBox(height: 8),
              Sel<String>([for (final e in ruleTriggers.entries) (e.key, e.value)], r['trigger'] as String, (v) => set(() {
                    r['trigger'] = v;
                    arg.text = switch (v) { 'new_file' => 'downloads', 'idle' => '30', _ => '' };
                  })),
              if (_hints.containsKey(r['trigger'])) ...[const SizedBox(height: 8), TextField(controller: arg, decoration: InputDecoration(hintText: _hints[r['trigger']]))],
              const SizedBox(height: 20),
              KText('Haz esto', style: label(ctx)),
              const SizedBox(height: 8),
              Sel<String>([for (final e in ruleThens.entries) (e.key, e.value)], r['then'] as String, (v) => set(() => r['then'] = v)),
              const SizedBox(height: 8),
              TextField(
                controller: val,
                maxLines: 2,
                decoration: InputDecoration(
                    hintText: tr(switch (r['then']) {
                  'recipe' => 'Nombre del modo (por ejemplo, Modo estudio)',
                  'order' => 'Lo que le pedirías a Kairo (por ejemplo, pon música tranquila)',
                  _ => 'Texto del aviso ({file} es el archivo, {app} el programa)',
                })),
              ),
            ]),
          ),
          actions: [
            Btn('Cancelar', onTap: () => Navigator.pop(ctx, false)),
            Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _save({...r, 'arg': _hints.containsKey(r['trigger']) ? arg.text : '', 'value': val.text.trim().isEmpty && r['then'] == 'notify' ? 'Ha pasado: ${ruleTriggers[r['trigger']]}' : val.text, 'name': ''});
  }

  // ─────────────── A su hora ───────────────

  static String _rep(Object? r) => switch (r) { 'daily' => 'Cada día', 'weekdays' => 'Lunes a viernes', _ => 'Una vez' };

  Future<void> _editTime([Map<String, dynamic>? t]) async {
    final text = TextEditingController(text: '${t?['text'] ?? ''}');
    var time = '${t?['time'] ?? '09:00'}', rep = '${t?['repeat'] ?? 'daily'}';
    final ok = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => KDialog(
          title: KText(t == null ? 'A una hora fija' : 'Cambiar la hora'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: text, autofocus: t == null, maxLines: 3, minLines: 2, decoration: InputDecoration(hintText: tr('Qué tiene que hacer (por ejemplo: dime el espacio libre del disco)'))),
              const SizedBox(height: 14),
              Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () async {
                      final p = time.split(':');
                      final v = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
                      if (v != null) set(() => time = '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}');
                    },
                    child: SelBox(time),
                  ),
                ),
                Seg<String>(const [('daily', 'Cada día'), ('weekdays', 'Lunes a viernes'), ('once', 'Una vez')], rep, (v) => set(() => rep = v)),
              ]),
              const SizedBox(height: 14),
              KText('Funciona con la PC encendida. Lo delicado te pedirá permiso.', style: dim(ctx, 13)),
            ]),
          ),
          actions: [
            if (t != null) Btn('Borrar', kind: BtnKind.danger, onTap: () => Navigator.pop(ctx, 'del')),
            Btn('Cancelar', onTap: () => Navigator.pop(ctx)),
            Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, 'ok')),
          ],
        ),
      ),
    );
    if (ok == null || (ok == 'ok' && text.text.trim().isEmpty)) return;
    try {
      if (t != null) await s.client.schedDel('${t['id']}');
      if (ok == 'ok') await s.client.schedAdd(text.text.trim(), time, rep);
    } catch (_) {
      if (mounted) toast(context, 'No se pudo guardar (como mucho, 30)');
    }
    await _load();
    await s.pc.refreshDay();
  }

  Widget _hours() {
    final k = K.of(context);
    final own = [for (final e in s.pc.next) if (const {'summary', 'bedtime', 'nightOff'}.contains(e['kind'])) {'time': nextHour(e['ts'] as num?), 'text': e['title'], 'repeat': 'daily', 'own': true}];
    final l = <Map<String, dynamic>>[...sched, ...own];
    double hr(String t) {
      final p = t.split(':');
      return (int.tryParse(p.first) ?? 0) + (int.tryParse(p.last) ?? 0) / 60;
    }

    l.sort((a, b) => '${a['time']}'.compareTo('${b['time']}'));
    if (widget.compact || l.isEmpty) {
      return Glass(
        radius: 20,
        pad: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [
          if (l.isEmpty) SettingRow('Nada programado todavía', sub: 'Por ejemplo, «cada día a las 8:30, dime las noticias»'),
          for (final (i, t) in l.indexed) ...[
            if (i > 0) Divider(color: k.line),
            SettingRow('${t['text']}', sub: '${t['time']}, ${_rep(t['repeat']).toLowerCase()}', onTap: t['own'] == true ? null : () => _editTime(t),
                trailing: t['own'] == true
                    ? null
                    : KSw(value: t['enabled'] == true, onChanged: (v) async {
                        await s.client.schedToggle('${t['id']}', v);
                        await _load();
                        await s.pc.refreshDay();
                      })),
          ],
        ]),
      );
    }
    return LayoutBuilder(builder: (_, c) {
      final w = c.maxWidth - 72;
      final now = DateTime.now().hour + DateTime.now().minute / 60;
      final from = [8.0, ...l.map((t) => hr('${t['time']}') - .3), now - .3].reduce((a, b) => a < b ? a : b).clamp(0.0, 24.0);
      double x(double h) => (h - from) / (24.4 - from) * w;
      // Si dos caen muy juntas, la segunda baja una fila para que se lean las dos.
      final ends = <double>[];
      final rows = <int>[];
      for (final t in l) {
        final a = x(hr('${t['time']}'));
        var r = ends.indexWhere((e) => e <= a);
        if (r < 0) {
          r = ends.length;
          ends.add(0);
        }
        ends[r] = a + 128;
        rows.add(r);
      }
      final hh = 118.0 + (ends.length - 1) * 70;
      return Glass(
        pad: const EdgeInsets.fromLTRB(36, 34, 36, 24),
        child: SizedBox(
          height: hh,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 0, right: 0, top: 22, height: 8, child: DecoratedBox(decoration: BoxDecoration(color: k.q2, borderRadius: BorderRadius.circular(4)))),
            Positioned(left: 0, width: x(now).clamp(0, w), top: 22, height: 8, child: DecoratedBox(decoration: BoxDecoration(color: k.q2, borderRadius: const BorderRadius.horizontal(left: Radius.circular(4))))),
            Positioned(left: x(now), top: 12, width: 2, height: 28, child: DecoratedBox(decoration: BoxDecoration(color: k.accent, borderRadius: BorderRadius.circular(1)))),
            Positioned(left: x(now) - 20, top: -10, child: Clock((_, t) => Text(t, style: ts(13.5, w: FontWeight.w600, c: k.act)))),
            for (final (i, t) in l.indexed)
              Positioned(
                left: x(hr('${t['time']}')).clamp(0, w - 60),
                top: 17,
                child: MouseRegion(
                  cursor: t['own'] == true ? MouseCursor.defer : SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: t['own'] == true ? null : () => _editTime(t),
                    child: Opacity(
                      opacity: t['own'] == true || t['enabled'] == true ? 1 : .45,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hr('${t['time']}') > now ? k.s1 : k.sil,
                            border: hr('${t['time']}') > now ? Border.all(color: k.sil, width: 5) : null,
                          ),
                        ),
                        SizedBox(height: 12 + rows[i] * 70),
                        Text('${t['time']}', style: ts(13, c: k.mute)),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text('${t['text']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w500, c: k.fg))),
                        Text(tr(_rep(t['repeat'])), style: ts(13, c: k.mute)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context), small = widget.compact;
    if (loading) return const Padding(padding: EdgeInsets.all(30), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))));
    Widget head(String t, double size, String b, VoidCallback f, {bool primary = false}) => Row(children: [
          Expanded(child: KText(t, style: display(context, size))),
          Btn(b, icon: KI.add, kind: primary ? BtnKind.primary : BtnKind.soft, small: !primary, onTap: f),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (small) Align(alignment: Alignment.centerLeft, child: Btn('Nueva regla', icon: KI.add, kind: BtnKind.primary, onTap: _edit)) else head('Reglas', 30, 'Nueva regla', _edit, primary: true),
      SizedBox(height: small ? 16 : 22),
      Glass(
        radius: 20,
        pad: EdgeInsets.symmetric(horizontal: small ? 16 : 24),
        child: Column(children: [
          if (rules.isEmpty)
            SettingRow('Aún no tienes reglas', sub: 'Pídelas hablando o empieza con una de las de abajo'),
          for (final (i, r) in rules.indexed) _rule(r, i == rules.length - 1),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 9, 18, 0),
        child: KText('Toca una palabra para cambiarla. También puedes pedirlas hablando: «cuando llegue un PDF, avísame».', style: ts(13, c: k.mute, h: 1.45)),
      ),
      const SizedBox(height: 38),
      head('A su hora', 22, 'Añadir', _editTime),
      const SizedBox(height: 16),
      ListenableBuilder(listenable: s.pc, builder: (_, __) => _hours()),
      const SizedBox(height: 38),
      Section('Para empezar', [
        for (final t in _templates)
          if (!rules.any((r) => r['trigger'] == t.$2['trigger'] && r['value'] == t.$2['value'])) SettingRow(t.$1, trailing: Btn('Usar', small: true, onTap: () => _save({...t.$2, 'name': t.$1}))),
      ], note: 'Las reglas viven en la PC y funcionan aunque el móvil esté apagado.'),
    ]);
  }
}
