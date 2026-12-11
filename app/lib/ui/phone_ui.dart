import 'dart:async';
import 'package:flutter/material.dart';
import '../net/guard.dart';
import 'app.dart';
import 'chat.dart';
import 'chatmenu.dart';
import 'controls.dart' show editRecipe, modeIcon, modeName;
import 'day.dart' show CheckDot, Fade, addNote, askText, brightSlide;
import 'desktop.dart' show runMode;
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'mobile.dart' show MobileChatPage, OfflineChatPage;
import 'now_playing.dart';
import 'panel.dart';
import 'pc.dart';
import 'phone_tools.dart';
import 'remote.dart' show FilesPage;
import 'rules_ui.dart';
import 'settings.dart' show PhoneRow, SettingsScreen, phonePage;
import 'voice.dart';

Future<void> go(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

/// Hoja de permiso desde abajo: icono, pregunta y dos botones grandes.
class AskSheet extends StatelessWidget {
  const AskSheet({super.key, required this.title, required this.text, required this.yes, required this.no, required this.onYes, required this.onNo, this.extra, this.finger = true});
  final String title, text, yes, no;
  final VoidCallback onYes, onNo;
  final Widget? extra;
  final bool finger;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, 10 + MediaQuery.paddingOf(context).bottom),
      child: Glass(
        kind: GlassKind.bar,
        radius: 38,
        pad: const EdgeInsets.fromLTRB(24, 30, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, color: k.q), child: KIcon(finger ? KI.fingerprint : KI.lock, size: 34, color: k.accent)),
          const SizedBox(height: 18),
          Text(tr(title), textAlign: TextAlign.center, style: display(context, 22)),
          const SizedBox(height: 8),
          Text(tr(text), textAlign: TextAlign.center, style: ts(15, c: k.mute)),
          ?extra,
          const SizedBox(height: 24),
          Btn(yes, kind: BtnKind.primary, wide: true, height: 52, size: 16.5, onTap: onYes),
          const SizedBox(height: 10),
          Btn(no, wide: true, height: 52, size: 16.5, onTap: onNo),
        ]),
      ),
    );
  }
}

Future<bool> askSheet(BuildContext context, {required String title, required String text, required String yes, required String no}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C020408),
      isScrollControlled: true,
      builder: (ctx) => AskSheet(title: title, text: text, yes: yes, no: no, finger: Guard.instance.confirmAuth, onYes: () => Navigator.pop(ctx, true), onNo: () => Navigator.pop(ctx, false)),
    ) ??
    false;

/// Suspender, reiniciar o apagar la PC, con huella.
Future<void> phonePower(BuildContext context, Session s, String a) async {
  final (t, d, ok) = powerWords(a);
  final f = Guard.instance.confirmAuth;
  if (!await askSheet(context, title: t, text: a == 'sleep' ? d : 'Perderás lo que no hayas guardado. Podrás encenderla desde aquí.', yes: f ? '$ok con la huella' : ok, no: 'Dejarla encendida')) return;
  if (!context.mounted || !await Guard.instance.verify(context, t)) return;
  final m = await s.pc.power(a);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(m),
    duration: Duration(seconds: a == 'sleep' ? 4 : 28),
    action: a == 'sleep' ? null : SnackBarAction(label: tr('Cancelar'), onPressed: () => s.pc.run('cancel_shutdown')),
  ));
}

/// Barra de abajo: Día, Controles, Pantalla y Más.
class PhoneTabs extends StatelessWidget {
  const PhoneTabs(this.tab, this.on, {super.key});
  final int tab;
  final ValueChanged<int> on;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Glass(
      kind: GlassKind.bar,
      radius: 32,
      height: 64,
      pad: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(children: [
        for (final (i, (t, ic)) in const [('Inicio', KI.clock), ('Controles', KI.sliders), ('Pantalla', KI.desktop), ('Más', KI.more)].indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == tab,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => on(i),
                child: AnimatedContainer(
                  duration: motionOn ? const Duration(milliseconds: 180) : Duration.zero,
                  height: 52,
                  decoration: BoxDecoration(color: i == tab ? k.q : Colors.transparent, borderRadius: BorderRadius.circular(26)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    KIcon(ic, size: 22, color: i == tab ? k.act : k.ink2),
                    const SizedBox(height: 2),
                    Text(tr(t), maxLines: 1, style: ts(10.5, w: i == tab ? FontWeight.w600 : FontWeight.w500, c: i == tab ? k.act : k.ink2)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

Widget _title(BuildContext context, String t, {String? sub, Widget? right}) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KText(t, style: display(context, 32)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(tr(sub), style: ts(15, c: K.of(context).mute))),
          ]),
        ),
        ?right,
      ]),
    );

/// Fila de la línea del tiempo en el móvil.
class _Me extends StatelessWidget {
  const _Me(this.h, this.q, this.s, {this.last = false, this.onTap, this.onLong, this.right});
  final String h, q, s;
  final bool last;
  final VoidCallback? onTap, onLong;
  final Widget? right;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLong,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 46, child: Padding(padding: const EdgeInsets.only(top: 11), child: Text(h, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: ts(h.length > 6 ? 11.5 : 13.5, c: k.mute)))),
        const SizedBox(width: 14),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: last ? Colors.transparent : k.line))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(q, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, c: k.fg, h: 1.35)),
                  if (s.isNotEmpty) Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, c: k.mute)),
                ]),
              ),
              if (right != null) Padding(padding: const EdgeInsets.only(left: 12), child: right),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ─────────────── Día ───────────────

class PhoneDay extends StatelessWidget {
  const PhoneDay(this.s, {super.key});
  final Session s;

  Future<void> _ask(BuildContext context, String t) async {
    final id = await s.newChat();
    if (id != null && context.mounted) await go(context, MobileChatPage(s, id, autoSend: t));
    await s.pc.refreshDay();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context), pc = s.pc;
    return LayoutBuilder(builder: (context, c) {
      final n = (c.maxHeight * .483).roundToDouble(), pt = MediaQuery.paddingOf(context).top;
      return ListenableBuilder(
        listenable: pc,
        builder: (context, _) {
          final past = pc.past.reversed.toList(), next = pc.next;
          Future<void> then(Future<Object?> f) async {
            try {
              await f;
            } catch (_) {}
            await pc.refreshDay();
          }

          return Stack(children: [
            Positioned(left: 0, right: 0, top: n, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: k.next, border: Border(top: BorderSide(color: k.nextLine))))),
            Positioned(
              left: 0,
              right: 0,
              top: pt,
              child: _title(context, 'Hoy',
                  sub: 'Tu PC está encendida',
                  right: IconB(KI.power, tip: 'Apagar la PC', size: 40, iconSize: 20, fill: true, onTap: () => phonePower(context, s, 'shutdown'))),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: pt + 96,
              height: n - 36 - pt - 96,
              child: past.isEmpty
                  ? Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.only(bottom: 14), child: KText('Aquí irá quedando lo que hagas hoy', style: ts(15.5, c: k.mute))))
                  : Fade(
                      child: ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.only(top: 24),
                        itemCount: past.length,
                        itemBuilder: (_, i) {
                          final e = past[i], chat = e['kind'] == 'chat';
                          return _Me(evHour(e['ts'] as num?).split(' ').first, '${e['title']}', '${e['sub'] ?? ''}',
                              last: i == 0,
                              onTap: chat ? () => go(context, MobileChatPage(s, '${e['id']}')).then((_) => pc.refreshDay()) : null,
                              onLong: !chat
                                  ? null
                                  : () {
                                      final x = s.all.where((x) => x['id'] == e['id']).firstOrNull;
                                      if (x != null) showChatMenu(context, s, x).then((_) => pc.refreshDay());
                                    },
                              right: e['undo'] == true
                                  ? Btn('Deshacer', small: true, onTap: () async {
                                      try {
                                        final r = await s.client.q('undo');
                                        if (context.mounted) toast(context, '${r['message']}');
                                      } catch (_) {}
                                      await pc.refreshDay();
                                    })
                                  : null);
                        },
                      ),
                    ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: n + 48,
              bottom: 0,
              child: next.isEmpty
                  ? Align(alignment: Alignment.topLeft, child: KText('No hay nada más por delante', style: ts(15.5, c: k.mute)))
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 110),
                      itemCount: next.length,
                      itemBuilder: (_, i) {
                        final e = next[i], id = '${e['id'] ?? ''}';
                        return _Me(e['ts'] == null ? '—' : nextHour(e['ts'] as num?), nextTitle(e), nextSub({...e, 'sub': ''}),
                            last: i == next.length - 1,
                            // Mantener pulsado: quitarlo.
                            onLong: !const {'task', 'sched', 'timer', 'focus'}.contains(e['kind'])
                                ? null
                                : () async {
                                    if (!await confirmDialog(context, '¿Quitarlo?', '${e['title']}', ok: 'Quitar', danger: true)) return;
                                    await then(switch ('${e['kind']}') {
                                      'task' => s.client.call('task_del', {'id': id}),
                                      'sched' => s.client.schedDel(id),
                                      'timer' => s.client.call('timer_cancel', {'id': id}),
                                      _ => pc.focus(0),
                                    });
                                  },
                            right: switch ('${e['kind']}') {
                              'task' => CheckDot(key: ValueKey(id), onTap: () => then(s.client.call('task_done', {'id': id, 'done': true}))),
                              'sched' => KSw(value: e['on'] == true, onChanged: (v) => then(s.client.schedToggle(id, v))),
                              _ => null,
                            });
                      },
                    ),
            ),
            Positioned(left: 0, right: 0, top: n - 1, child: const NowLine()),
            Positioned(
              left: 16,
              right: 16,
              bottom: c.maxHeight - n - 30,
              child: Composer(height: 60, onSend: (t) => _ask(context, t), onVoice: () => go(context, CarModePage(s)).then((_) => pc.refreshDay())),
            ),
          ]);
        },
      );
    });
  }
}

// ─────────────── PC apagada ───────────────

class PhoneOff extends StatefulWidget {
  const PhoneOff(this.s, {super.key});
  final Session s;
  @override
  State<PhoneOff> createState() => _PhoneOffState();
}

class _PhoneOffState extends State<PhoneOff> {
  Session get s => widget.s;
  bool guard = false, busy = false;

  @override
  void initState() {
    super.initState();
    GuardClient.available.then((v) => mounted ? setState(() => guard = v) : null);
  }

  Future<void> _wake() async {
    setState(() => busy = true);
    final ok = await s.client.wake();
    if (!mounted) return;
    setState(() => busy = false);
    toast(context, ok ? 'Señal enviada. Tarda un minuto en encenderse.' : s.client.wakeStatus.value);
  }

  /// Guardián de la PC: abre Kairo o controla la energía aunque Kairo esté cerrado.
  Future<void> _guard(String cmd, String what) async {
    if (cmd == 'shutdown' || cmd == 'restart' || cmd == 'sleep') {
      final (t, d, ok) = powerWords(cmd);
      if (!await askSheet(context, title: t, text: d, yes: ok, no: 'Cancelar')) return;
      if (!mounted || !await Guard.instance.verify(context, what, force: true)) return;
    }
    final (_, msg) = await GuardClient.send(cmd);
    if (mounted) toast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context), st = s.client.state.value;
    final busyConn = st == 'conectando' || st == 'reconectando';
    return LayoutBuilder(builder: (context, c) {
      final n = (c.maxHeight * .557).roundToDouble(), pt = MediaQuery.paddingOf(context).top;
      return Stack(children: [
        Positioned(left: 0, right: 0, top: n, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: k.next, border: Border(top: BorderSide(color: k.nextLine))))),
        Positioned(
          left: 0,
          right: 0,
          top: pt,
          child: _title(context, 'Hoy',
              sub: busyConn ? 'Buscando tu PC' : st == 'rechazado' ? 'La PC ya no reconoce este móvil' : 'Tu PC está apagada',
              right: IconB(KI.refresh, tip: 'Buscar otra vez', size: 40, iconSize: 20, fill: true, onTap: s.client.connect)),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: (n - 226) / 2 + pt / 2 + 20,
          child: Column(children: [
            Press(
              child: GestureDetector(
                onTap: busy ? null : _wake,
                child: Glass(
                  radius: 74,
                  width: 148,
                  height: 148,
                  child: Center(child: busy ? const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 3)) : KIcon(KI.power, size: 62, color: k.accent)),
                ),
              ),
            ),
            const SizedBox(height: 20),
            KText('Encender la PC', style: ts(18, w: FontWeight.w600, c: k.fg)),
            const SizedBox(height: 2),
            ValueListenableBuilder<String>(
                valueListenable: s.client.wakeStatus,
                builder: (_, w, __) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40), child: Text(tr(w.isEmpty ? tr('Funciona también fuera de casa') : w), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14.5, c: k.mute)))),
          ]),
        ),
        Positioned(left: 0, right: 0, top: n - 1, child: const NowLine()),
        Positioned(
          left: 24,
          right: 24,
          top: n + 26,
          bottom: 0,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: s.client.queue,
            builder: (_, q, __) => ListView(padding: const EdgeInsets.only(bottom: 110), children: [
              KText(q.isEmpty ? 'Déjale algo para cuando se encienda' : 'Al encenderse hará esto', style: ts(17, w: FontWeight.w600, c: k.fg)),
              const SizedBox(height: 6),
              for (final (i, t) in q.indexed) _Me('${i + 1}', t, '', last: i == q.length - 1),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                Btn(q.isEmpty ? 'Dejarle una tarea' : 'Dejarle otra tarea', icon: KI.add, onTap: () async {
                  final t = await askText(context, 'Al encenderse', hint: 'Por ejemplo: abre el correo', ok: 'Dejársela', max: 500);
                  if (t != null && t.isNotEmpty) await s.client.queueAdd(t);
                }),
                if (q.isNotEmpty) Btn('Vaciar', onTap: s.client.queueClear),
                Btn('Preguntar a la IA', icon: KI.chat, onTap: () => go(context, OfflineChatPage(s))),
                if (guard) ...[
                  Btn('Abrir Kairo en la PC', icon: KI.desktop, onTap: () => _guard('start', 'Abrir Kairo')),
                  Btn('Suspender', onTap: () => _guard('sleep', 'Suspender la PC')),
                  Btn('Reiniciar', onTap: () => _guard('restart', 'Reiniciar la PC')),
                  Btn('Apagar', onTap: () => _guard('shutdown', 'Apagar la PC')),
                  Btn('Cancelar el apagado', onTap: () => _guard('cancel', 'Cancelar el apagado')),
                ],
              ]),
            ]),
          ),
        ),
      ]);
    });
  }
}

// ─────────────── Controles ───────────────

class PhoneControls extends StatefulWidget {
  const PhoneControls(this.s, {super.key});
  final Session s;
  @override
  State<PhoneControls> createState() => _PhoneControlsState();
}

class _PhoneControlsState extends State<PhoneControls> {
  Session get s => widget.s;
  PcState get pc => s.pc;

  @override
  void initState() {
    super.initState();
    unawaited(pc.loadSound());
  }

  static String _short(Object? n) => '$n'.replaceAll(RegExp(r'\s*\(.*\)'), '');

  Future<void> _pickOut() async {
    if (pc.outputs.length < 2) return;
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final o in pc.outputs) SettingRow(_short(o['name']), onTap: () => Navigator.pop(ctx, '${o['name']}'), trailing: o['default'] == true ? KIcon(KI.check, color: K.of(ctx).accent) : null),
          ]),
        ),
      ),
    );
    if (v == null) return;
    await pc.run('set_audio_output', {'name': v});
    await pc.loadSound();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) {
        final m = pc.playing ? pc.music! : const <String, dynamic>{}, on = m['playing'] == true;
        final app = pc.apps.firstOrNull, left = pc.focusLeft;
        Widget quick(KIconData i, String t, VoidCallback f, {bool sel = false}) => Expanded(
              child: GestureDetector(
                onTap: f,
                child: Press(
                  child: Column(children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: sel
                          ? Container(decoration: BoxDecoration(gradient: down(k.met), borderRadius: BorderRadius.circular(24)), child: KIcon(i, size: 27, color: k.onMet))
                          : Glass(radius: 24, child: Center(child: KIcon(i, size: 27, color: k.fg))),
                    ),
                    const SizedBox(height: 7),
                    Text(tr(t), maxLines: 1, style: ts(12, w: FontWeight.w500, c: k.fg)),
                  ]),
                ),
              ),
            );
        return ListView(padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top, 20, 120), children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 16), child: KText('Controles', style: display(context, 32))),
          Glass(
            pad: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Row(children: [
              Cover(m, size: 54, radius: 13),
              const SizedBox(width: 14),
              Expanded(
                child: GestureDetector(
                  onTap: pc.playing ? () => showLyrics(context, s, m) : null,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr(pc.playing ? '${m['title']}' : tr('No suena nada')), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, w: FontWeight.w600, c: k.fg)),
                    Text(tr(pc.playing ? '${m['artist'] ?? m['app'] ?? ''}' : tr('Pon música en la PC')), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, c: k.mute)),
                  ]),
                ),
              ),
              IconB(on ? KI.pauseCircle : KI.playCircle, tip: on ? 'Pausar' : 'Reproducir', size: 44, iconSize: 30, color: k.fg, onTap: () => pc.media('play_pause')),
              IconB(KI.chevronRight, tip: 'Siguiente', size: 40, iconSize: 24, color: k.fg, onTap: () => pc.media('next')),
            ]),
          ),
          const SizedBox(height: 12),
          Glass(
            pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              VFade('General', pc.vol, KI.volume, h: 190, w: 72, onChanged: pc.setVol, onEnd: (v) => pc.setVol(v, send: true)),
              if (app != null) VFade(cap('${app['app']}'), ((app['volume'] as num?) ?? 0).toDouble(), appIcon('${app['app']}'), h: 190, w: 72, onChanged: (v) => pc.setApp(app, v), onEnd: (v) => pc.setApp(app, v, send: true)),
              VFade('Brillo', pc.bright, KI.sun, h: 190, w: 72, onChanged: pc.brightOk ? pc.setBright : null, onEnd: (v) => pc.setBright(v, send: true)),
            ]),
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            quick(KI.eye, left > 0 ? '$left min' : 'Concentrar', () => pc.focus(left > 0 ? 0 : 25), sel: left > 0),
            const SizedBox(width: 12),
            quick(KI.moon, 'Dormir', () => phonePower(context, s, 'sleep')),
            const SizedBox(width: 12),
            quick(KI.lock, 'Bloquear', () async {
              await pc.run('lock_screen');
              if (context.mounted) toast(context, 'PC bloqueada');
            }),
            const SizedBox(width: 12),
            quick(KI.power, 'Apagar', () => phonePower(context, s, 'shutdown')),
          ]),
          const SizedBox(height: 12),
          Glass(
            pad: const EdgeInsets.symmetric(horizontal: 18),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickOut,
              child: SizedBox(
                height: 52,
                child: Row(children: [
                  KText('Se oye por', style: ts(15, c: k.fg)),
                  const SizedBox(width: 16),
                  Expanded(child: Text(tr(_short((pc.outputs.where((o) => o['default'] == true).firstOrNull ?? pc.outputs.firstOrNull)?['name'] ?? '…')), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, c: k.mute))),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Padding(padding: const EdgeInsets.only(left: 4, bottom: 12), child: KText('Modos', style: display(context, 20))),
          Glass(
            radius: 20,
            pad: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              for (final r in pc.recipes) _mode(context, r),
              PhoneRow(KI.add, 'Crear uno', plain: true, last: true, onTap: () => editRecipe(context, s, null)),
            ]),
          ),
          const SizedBox(height: 26),
          if (pc.apps.length > 1) ...[
            Glass(
              radius: 20,
              pad: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                KText('Cada programa', style: ts(15, w: FontWeight.w600, c: k.fg)),
                for (final a in pc.apps) ...[
                  Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(cap('${a['app']}'), style: ts(13, c: k.mute))),
                  HSlide(appIcon('${a['app']}'), ((a['volume'] as num?) ?? 0).toDouble(), onChanged: (v) => pc.setApp(a, v), onEnd: (v) => pc.setApp(a, v, send: true)),
                ],
                const SizedBox(height: 14),
                KText('Brillo', style: ts(13, c: k.mute)),
                const SizedBox(height: 6),
                brightSlide(pc),
              ]),
            ),
            const SizedBox(height: 14),
          ],
          ControlPanel(s, compact: true),
        ]);
      },
    );
  }

  Widget _mode(BuildContext context, Map<String, dynamic> r) => GestureDetector(
        onLongPress: () => editRecipe(context, s, r),
        child: PhoneRow(modeIcon('${r['name']}'), modeName('${r['name']}'), plain: true, sub: ((r['steps'] as List?) ?? const []).join(', '), onTap: () => runMode(context, s, '${r['name']}')),
      );
}

// ─────────────── Más ───────────────

class PhoneMore extends StatefulWidget {
  const PhoneMore(this.s, {super.key});
  final Session s;
  @override
  State<PhoneMore> createState() => _PhoneMoreState();
}

class _PhoneMoreState extends State<PhoneMore> {
  Session get s => widget.s;
  int? active;

  @override
  void initState() {
    super.initState();
    _rules();
  }

  Future<void> _rules() async {
    try {
      final r = await s.client.q('rules_list');
      active = [for (final x in (r['rules'] as List? ?? const [])) if ((x as Map)['enabled'] == true) x].length;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  /// Lo que necesita la PC encendida avisa en vez de abrir una página vacía.
  void _on(Widget Function() p) => s.online ? go(context, p()).then((_) => _rules()) : toast(context, 'Enciende la PC para usar esto');

  @override
  Widget build(BuildContext context) {
    Widget group(List<Widget> l) => Padding(padding: const EdgeInsets.only(bottom: 18), child: Glass(radius: 20, pad: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: l)));
    final g = Guard.instance;
    return ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top, 16, 110), children: [
      Padding(padding: const EdgeInsets.fromLTRB(8, 18, 8, 18), child: KText('Más', style: display(context, 32))),
      group([
        PhoneRow(KI.share, 'Archivos', sub: 'Enviar, traer y escanear', onTap: () => _on(() => FilesPage(s))),
        PhoneRow(KI.mic, 'Manos libres', onTap: () => go(context, CarModePage(s))),
        PhoneRow(KI.queue, 'Reglas', sub: active == null ? null : active == 1 ? '1 activa' : '$active activas', last: true,
            onTap: () => _on(() => Builder(builder: (c) => phonePage(c, 'Reglas', RulesSection(s, compact: true))))),
      ]),
      group([
        PhoneRow(KI.power, 'Encender la PC a distancia', onTap: () => go(context, SettingsScreen(s, only: 'Encender la PC'))),
        PhoneRow(KI.bell, 'Avisos', onTap: () => go(context, SettingsScreen(s, only: 'Avisos'))),
        PhoneRow(KI.shield, 'Seguridad', sub: g.lockApp || g.confirmAuth ? 'Huella activada' : 'Sin huella', onTap: () => go(context, SettingsScreen(s, only: 'Seguridad')).then((_) => mounted ? setState(() {}) : null)),
        PhoneRow(KI.sliders, 'Ajustes', last: true, onTap: () => go(context, SettingsScreen(s))),
      ]),
      group([
        PhoneRow(KI.search, 'Buscar en las conversaciones', onTap: () => _on(() => PhoneSearch(s))),
        PhoneRow(KI.note, 'Notas', onTap: () => _on(() => PhoneNotes(s))),
        PhoneRow(KI.mic, 'Nota de voz', onTap: () => _on(() => VoiceNotePage(s))),
        PhoneRow(KI.frame, 'Pasar diapositivas', onTap: () => _on(() => SlidesPage(s))),
        PhoneRow(KI.qr, 'Leer un QR y abrirlo en la PC', onTap: () => _on(() => QrToPcPage(s))),
        PhoneRow(KI.remote, 'Conectar con AnyDesk', last: true, onTap: () async {
          if (!s.online) return toast(context, 'Enciende la PC para usar esto');
          final id = await s.newChat();
          if (id != null && context.mounted) await go(context, MobileChatPage(s, id, autoSend: 'Abre AnyDesk para que me conecte desde el móvil (usa anydesk_connect) y dime el ID.'));
        }),
      ]),
    ]);
  }
}

/// Buscar en todas las conversaciones, incluidas las archivadas.
class PhoneSearch extends StatefulWidget {
  const PhoneSearch(this.s, {super.key});
  final Session s;
  @override
  State<PhoneSearch> createState() => _PhoneSearchState();
}

class _PhoneSearchState extends State<PhoneSearch> {
  Timer? _t;
  String q = '';
  List<Map<String, dynamic>>? r;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _go(String v) {
    q = v;
    _t?.cancel();
    if (v.trim().length < 2) return setState(() => r = null);
    _t = Timer(const Duration(milliseconds: 280), () async {
      try {
        final x = await widget.s.client.chatSearch(v);
        if (mounted && q == v) setState(() => r = x);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final arch = widget.s.all.where((c) => c['archived'] == true).toList();
    final l = r ?? [for (final c in arch) {'chatId': c['id'], 'title': c['title'], 'snippet': 'Archivada'}];
    return phonePage(
      context,
      'Buscar',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(autofocus: true, onChanged: _go, decoration: InputDecoration(hintText: tr('Una palabra que recuerdes'))),
        const SizedBox(height: 18),
        if (l.isEmpty)
          Empty(KI.search, r == null ? 'Escribe para buscar' : 'Nada con esa palabra')
        else
          Section(r == null ? 'Archivadas' : '', [for (final x in l) SettingRow('${x['title']}', sub: '${x['snippet'] ?? ''}', onTap: () => go(context, MobileChatPage(widget.s, '${x['chatId']}')))]),
      ]),
    );
  }
}

class PhoneNotes extends StatelessWidget {
  const PhoneNotes(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext context) => phonePage(
        context,
        'Notas',
        ListenableBuilder(
          listenable: s.pc,
          builder: (context, _) => s.pc.notes.isEmpty
              ? const Empty(KI.note, 'Sin notas', sub: 'Apunta lo que no quieras olvidar')
              : Section('', [
                  for (final n in s.pc.notes)
                    SettingRow('${n['text']}', trailing: IconB(KI.trash, tip: 'Borrar', size: 32, color: K.of(context).mute, onTap: () async {
                      await s.client.call('note_del', {'id': n['id']});
                      await s.pc.refreshDay();
                    })),
                ]),
        ),
        action: IconB(KI.add, tip: 'Nueva nota', size: 40, iconSize: 20, fill: true, onTap: () => addNote(context, s)),
      );
}
