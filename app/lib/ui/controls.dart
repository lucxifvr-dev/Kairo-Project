import 'dart:async';
import 'package:flutter/material.dart';
import '../actions/actions.dart' as act;
import 'app.dart';
import 'day.dart' show Fade, brightSlide;
import 'desktop.dart' show askPower, runMode;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'now_playing.dart';
import 'panel.dart';
import 'pc.dart';

/// Controles de la PC: sonido, música, pantalla, audio, energía y modos. Más abajo, el detalle (monitor, tareas, uso).
class ControlsPage extends StatefulWidget {
  const ControlsPage(this.s, {super.key});
  final Session s;
  @override
  State<ControlsPage> createState() => _ControlsPageState();
}

class _ControlsPageState extends State<ControlsPage> {
  Session get s => widget.s;
  PcState get pc => s.pc;
  Timer? _tick;
  bool _over = false;

  @override
  void initState() {
    super.initState();
    unawaited(pc.loadSound());
    unawaited(pc.loadModes());
    // La barra de la canción avanza cada segundo.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted && pc.music?['playing'] == true ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 80).clamp(600.0, 1140.0);
        double col(int n) => (w - 11 * 16) / 12 * n + (n - 1) * 16;
        return Fade(from: 56, child: ListView(padding: EdgeInsets.fromLTRB((c.maxWidth - w) / 2, 88, (c.maxWidth - w) / 2, 40), children: [
          ListenableBuilder(
            listenable: pc,
            builder: (context, _) => Column(children: [
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: col(7), child: _sound(context)),
                  const SizedBox(width: 16),
                  SizedBox(width: col(5), child: _music(context)),
                ]),
              ),
              const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: col(4), child: _screen(context)),
                  const SizedBox(width: 16),
                  SizedBox(width: col(4), child: _audio(context)),
                  const SizedBox(width: 16),
                  SizedBox(width: col(4), child: _power(context)),
                ]),
              ),
              const SizedBox(height: 16),
              _modes(context, w),
            ]),
          ),
          const SizedBox(height: 34),
          ControlPanel(s),
        ]));
      });

  Widget _h(BuildContext context, String t, double gap) =>
      Padding(padding: EdgeInsets.only(bottom: gap), child: Text(tr(t), style: ts(15, w: FontWeight.w600, c: K.of(context).fg, h: 1.3)));

  Widget _li(BuildContext context, String t, Widget right, {bool last = false}) => Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: last ? Colors.transparent : K.of(context).line))),
        child: Row(children: [Expanded(child: Text(tr(t), style: ts(14.5, c: K.of(context).fg))), const SizedBox(width: 12), Flexible(child: Align(alignment: Alignment.centerRight, child: right))]),
      );

  Widget _sound(BuildContext context) {
    final apps = pc.apps.take(4).toList();
    return Glass(
      pad: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h(context, 'Sonido', 18),
        Row(mainAxisAlignment: apps.length > 2 ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start, children: [
          VFade('General', pc.vol, KI.volume, onChanged: pc.setVol, onEnd: (v) => pc.setVol(v, send: true)),
          for (final a in apps) ...[
            if (apps.length <= 2) const SizedBox(width: 44),
            VFade(cap('${a['app']}'), ((a['volume'] as num?) ?? 0).toDouble(), appIcon('${a['app']}'), onChanged: (v) => pc.setApp(a, v), onEnd: (v) => pc.setApp(a, v, send: true)),
          ],
          if (apps.isEmpty && pc.soundLoaded)
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: SizedBox(width: 260, child: KText('Cuando un programa suene, aquí podrás subirlo o bajarlo sin tocar los demás.', style: ts(14, c: K.of(context).mute))),
            ),
        ]),
      ]),
    );
  }

  static String _mmss(num s) => '${s ~/ 60}:${(s.toInt() % 60).toString().padLeft(2, '0')}';

  Widget _music(BuildContext context) {
    final k = K.of(context);
    final m = pc.playing ? pc.music! : const <String, dynamic>{};
    final on = m['playing'] == true, dur = (m['dur'] as num?) ?? 0;
    var pos = (m['pos'] as num?) ?? 0;
    if (on && m['upd'] is num) pos += (DateTime.now().millisecondsSinceEpoch - (m['upd'] as num)) / 1000;
    pos = dur > 0 ? pos.clamp(0, dur) : 0;
    Widget round(KIconData i, String tip, VoidCallback f, {bool flip = false}) => IconB(i, tip: tip, size: 46, iconSize: 20, fill: true, flip: flip, onTap: pc.playing ? f : null);
    return MouseRegion(onEnter: (_) => setState(() => _over = true), onExit: (_) => setState(() => _over = false), child: Glass(
      pad: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Cover(m, size: 124, radius: 20),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(pc.playing ? '${m['title']}' : tr('No suena nada')), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(21, w: FontWeight.w600, c: k.fg, h: 1.2, ls: -.42)),
              const SizedBox(height: 3),
              Text(tr(pc.playing ? ('${m['artist'] ?? ''}'.isEmpty ? '${m['app']}' : '${m['artist']}') : tr('Pon música en cualquier programa')), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15, c: k.mute)),
              // Letra y «algo parecido» salen al pasar el ratón.
              if (pc.playing && _over) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Btn('Letra', small: true, onTap: () => showLyrics(context, s, m)),
                  const SizedBox(width: 8),
                  Flexible(child: Btn('Algo parecido', small: true, onTap: () => playSimilar(context, s))),
                ]),
              ],
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Container(
                height: 6,
                color: k.q2,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(widthFactor: dur > 0 ? pos / dur : 0, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(gradient: down(k.fill)))),
              ),
            ),
            const SizedBox(height: 7),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(dur > 0 ? _mmss(pos) : '', style: ts(13, c: k.mute)), Text(dur > 0 ? _mmss(dur) : '', style: ts(13, c: k.mute))]),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          round(KI.chevronRight, 'Anterior', () => pc.media('previous'), flip: true),
          const SizedBox(width: 14),
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: down(k.fill)),
            child: IconB(on ? KI.pauseCircle : KI.playCircle, tip: on ? 'Pausar' : 'Reproducir', size: 60, iconSize: 26, color: k.onFill, onTap: () => pc.media('play_pause')),
          ),
          const SizedBox(width: 14),
          round(KI.chevronRight, 'Siguiente', () => pc.media('next')),
        ]),
      ]),
    ));
  }

  Widget _screen(BuildContext context) => Glass(
        pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _h(context, 'Pantalla', 14),
          brightSlide(pc),
          const SizedBox(height: 10),
          _li(context, 'Luz nocturna', KSw(value: pc.night == true, onChanged: (v) => pc.night == null ? pc.run('open_night_light') : pc.setNight(v))),
          ValueListenableBuilder<bool>(
            valueListenable: act.Actions.screenEnabled,
            builder: (_, on, __) => _li(context, 'Control de pantalla', KSw(value: on, onChanged: (v) => s.host?.setScreen(v)), last: true),
          ),
        ]),
      );

  static String short(String n) => n.replaceAll(RegExp(r'\s*\(.*\)'), '');

  int _sleep = 0;

  Widget _audio(BuildContext context) {
    final k = K.of(context);
    Widget pick(List<Map<String, dynamic>> l, String actName) {
      final cur = l.where((x) => x['default'] == true).firstOrNull;
      final t = Text(tr(l.isEmpty ? (pc.soundLoaded ? 'Ninguno' : '…') : short('${(cur ?? l.first)['name']}')), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, c: k.mute));
      if (l.length < 2) return t;
      return PopupMenuButton<String>(
        tooltip: '',
        borderRadius: BorderRadius.circular(8),
        position: PopupMenuPosition.under,
        onSelected: (v) async {
          final r = await pc.run(actName, {'name': v});
          if (context.mounted && r != null) toast(context, '${r['message']}');
          await pc.loadSound();
        },
        itemBuilder: (_) => [for (final x in l) PopupMenuItem(value: '${x['name']}', height: 36, child: Text('${x['name']}', style: ts(14, c: x == cur ? k.act : k.fg, w: x == cur ? FontWeight.w600 : FontWeight.w400)))],
        child: MouseRegion(cursor: SystemMouseCursors.click, child: t),
      );
    }

    return Glass(
      pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _h(context, 'Audio', 4),
        _li(context, 'Se oye por', pick(pc.outputs, 'set_audio_output')),
        _li(context, 'Micrófono', pick(pc.mics, 'set_microphone')),
        _li(
            context,
            'Parar la música en',
            Sel<int>(const [(0, 'Nunca'), (15, '15 min'), (30, '30 min'), (45, '45 min'), (60, '1 hora'), (90, '1 h 30')], _sleep, (v) async {
              setState(() => _sleep = v);
              final r = await pc.run('sleep_timer', {'minutes': v, 'suspend': false});
              if (context.mounted && r != null) toast(context, '${r['message']}');
              await pc.refreshDay();
            }),
            last: true),
      ]),
    );
  }

  Widget _power(BuildContext context) {
    final k = K.of(context);
    Widget b(KIconData i, String t, VoidCallback f) => Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconB(i, tip: t, size: 52, iconSize: 21, fill: true, onTap: f),
            const SizedBox(height: 8),
            Text(tr(t), maxLines: 1, style: ts(12, c: k.fg)),
          ]),
        );
    return Glass(
      pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h(context, 'Energía', 14),
        Row(children: [
          b(KI.lock, 'Bloquear', () => pc.run('lock_screen')),
          b(KI.moon, 'Suspender', () => askPower(context, s, 'sleep')),
          b(KI.refresh, 'Reiniciar', () => askPower(context, s, 'restart')),
          b(KI.power, 'Apagar', () => askPower(context, s, 'shutdown')),
        ]),
        const SizedBox(height: 16),
        KText('Suspender, reiniciar y apagar te preguntan antes.', style: ts(13, c: k.mute)),
      ]),
    );
  }

  Widget _modes(BuildContext context, double w) {
    final left = pc.focusLeft;
    final cells = <Widget>[
      _Mode(KI.eye, 'Concentración', left > 0 ? 'Quedan $left min' : '25 min sin distracciones', on: left > 0, onTap: () => pc.focus(left > 0 ? 0 : 25)),
      for (final r in pc.recipes)
        _Mode(modeIcon('${r['name']}'), modeName('${r['name']}'), '${(r['steps'] as List?)?.length ?? 0} pasos',
            onTap: () => runMode(context, s, '${r['name']}'), onMenu: () => editRecipe(context, s, r)),
      _Mode(KI.add, 'Crear uno', 'Tú pones los pasos', onTap: () => editRecipe(context, s, null)),
    ];
    final cw = (w - 52 - 5 * 12) / 6;
    return Glass(
      width: w,
      pad: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h(context, 'Modos', 14),
        Wrap(spacing: 12, runSpacing: 18, children: [for (final c in cells) SizedBox(width: cw.floorToDouble(), child: c)]),
      ]),
    );
  }
}

/// «Modo dormir» → «Dormir».
String modeName(String n) {
  final t = n.replaceFirst(RegExp(r'^modo\s+', caseSensitive: false), '');
  return t.isEmpty ? n : t[0].toUpperCase() + t.substring(1);
}

KIconData modeIcon(String n) {
  final l = n.toLowerCase();
  if (l.contains('dormir') || l.contains('noche')) return KI.moon;
  if (l.contains('estudi') || l.contains('leer')) return KI.note;
  if (l.contains('trabaj') || l.contains('oficina')) return KI.checklist;
  if (l.contains('reuni') || l.contains('llamada')) return KI.mic;
  if (l.contains('música') || l.contains('musica')) return KI.music;
  if (l.startsWith('después') || l.startsWith('despues')) return KI.restore;
  return KI.bolt;
}

class _Mode extends StatefulWidget {
  const _Mode(this.icon, this.name, this.sub, {this.on = false, required this.onTap, this.onMenu});
  final KIconData icon;
  final String name, sub;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback? onMenu;
  @override
  State<_Mode> createState() => _ModeState();
}

class _ModeState extends State<_Mode> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTap: widget.onMenu,
        child: Press(
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.on ? null : k.q, gradient: widget.on ? down(k.met) : null),
              child: KIcon(widget.icon, size: 20, color: widget.on ? k.onMet : k.ink2),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(widget.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: FontWeight.w500, c: k.fg, h: 1.3)),
                Text(tr(widget.sub), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: k.mute)),
              ]),
            ),
            if (hover && widget.onMenu != null) IconB(KI.pencil, tip: 'Cambiar', size: 26, iconSize: 15, onTap: widget.onMenu),
          ]),
        ),
      ),
    );
  }
}

/// Crear o cambiar un modo: un nombre y un paso por línea, como se lo dirías a Kairo.
Future<void> editRecipe(BuildContext context, Session s, Map<String, dynamic>? r) async {
  final name = TextEditingController(text: '${r?['name'] ?? ''}');
  final steps = TextEditingController(text: r == null ? '' : (r['steps'] as List).join('\n'));
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => KDialog(
      title: KText(r == null ? 'Modo nuevo' : 'Cambiar el modo'),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: name, autofocus: r == null, maxLength: 40, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null, decoration: InputDecoration(hintText: tr('Nombre, por ejemplo «Trabajo»'))),
          const SizedBox(height: 10),
          TextField(controller: steps, minLines: 5, maxLines: 10, decoration: InputDecoration(hintText: tr('Un paso por línea, como se lo dirías a Kairo'))),
          const SizedBox(height: 10),
          KText('Lo delicado te pedirá permiso igualmente. También puedes decir «pon el modo Trabajo».', style: dim(ctx, 13)),
        ]),
      ),
      actions: [
        if (r != null) Btn('Borrar', kind: BtnKind.danger, onTap: () => Navigator.pop(ctx, 'del')),
        Btn('Cancelar', onTap: () => Navigator.pop(ctx)),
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
    if (context.mounted) toast(context, 'Hacen falta un nombre y entre 1 y 12 pasos');
  }
  Future<void>.delayed(const Duration(seconds: 1), () {
    name.dispose();
    steps.dispose();
  });
  await s.pc.loadModes();
}
