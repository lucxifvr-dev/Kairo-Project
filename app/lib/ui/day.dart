import 'dart:io';
import 'package:flutter/material.dart';
import 'app.dart';
import 'chat.dart';
import 'chatmenu.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'lock.dart' show LockWindow;
import 'now_playing.dart';
import 'pc.dart';

/// «El día» y la conversación (PC): arriba lo que pasó, una línea de luz con la hora de ahora y debajo lo que viene.
/// Al hablar, la línea baja y la conversación ocupa el sitio.
class DayPage extends StatefulWidget {
  const DayPage(this.s, {super.key, required this.chat, required this.onOpen, required this.onAsk, required this.onControls, required this.onCity});
  final Session s;
  final ChatController? chat;
  final void Function(String? id) onOpen;
  final void Function(String text) onAsk;
  final VoidCallback onControls, onCity;
  @override
  State<DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<DayPage> {
  final text = TextEditingController();
  final focus = FocusNode();
  Session get s => widget.s;
  PcState get pc => s.pc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? focus.requestFocus() : null);
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final talk = widget.chat != null;
    return FileDrop(
      onFiles: (l) {
        addFiles(text, l);
        focus.requestFocus();
      },
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final side = w >= 1180; // columna derecha
        return TweenAnimationBuilder<double>(
          tween: Tween(end: talk ? h - 96 : (h * .52).roundToDouble()),
          duration: motionOn ? const Duration(milliseconds: 620) : Duration.zero,
          curve: const Cubic(.32, .72, 0, 1),
          builder: (context, n, _) {
            final rx = w - 374.0;
            final sayW = side ? (rx - 396).clamp(300.0, 670.0) : w - 330;
            return Stack(clipBehavior: Clip.none, children: [
              // Plano de lo que viene
              Positioned(left: 0, right: 0, top: n, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: k.next, border: Border(top: BorderSide(color: k.nextLine))))),
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: motionOn ? const Duration(milliseconds: 380) : Duration.zero,
                  switchInCurve: const Interval(.35, 1, curve: Curves.easeOut),
                  switchOutCurve: const Interval(.5, 1, curve: Curves.easeIn),
                  child: talk
                      ? KeyedSubtree(key: ValueKey('c${widget.chat!.id}'), child: _talk(context, w, h, side, rx))
                      : KeyedSubtree(key: const ValueKey('dia'), child: _day(context, w, h, side, rx, sayW)),
                ),
              ),
              Positioned(left: 50, right: 56, top: n - 1, child: const NowLine()),
              Positioned(
                left: 45,
                top: n - 5,
                child: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: k.accent, boxShadow: [BoxShadow(color: k.glow, blurRadius: 18)])),
              ),
              Positioned(
                left: 50,
                top: n - 66,
                width: 200,
                child: _Still(child: Clock((_, t) => Text(t, textAlign: TextAlign.right, style: ts(52, w: FontWeight.w300, c: k.fg, h: 1, ls: -52 * .045)))),
              ),
              Positioned(
                left: 274,
                width: sayW,
                // La cápsula crece hacia arriba cuando el texto ocupa varias líneas.
                bottom: h - n - 32,
                child: _Still(child: ListenableBuilder(
                  listenable: widget.chat ?? text,
                  builder: (_, __) => Composer(
                    controller: text,
                    focus: focus,
                    enabled: s.online,
                    busy: widget.chat?.busy ?? false,
                    onStop: widget.chat?.cancel,
                    onSend: widget.onAsk,
                  ),
                )),
              ),
              if (side) Positioned(left: rx, width: 318, top: n - 32, child: PlayBar(s, onOpen: widget.onControls)),
            ]);
          },
        );
      }),
    );
  }

  // ─────────────── El día ───────────────

  Widget _day(BuildContext context, double w, double h, bool side, double rx, double sayW) {
    final n = (h * .52).roundToDouble();
    final ew = side ? sayW + 110 : w - 220;
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) {
        final past = pc.past.reversed.toList(), next = pc.next;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 164,
            width: ew,
            top: 60,
            height: n - 120,
            child: Fade(
              child: past.isEmpty
                  ? Align(alignment: Alignment.bottomLeft, child: _Ev('', tr(pc.day.isEmpty ? '' : 'Aquí irá quedando lo que hagas hoy'), '', last: true))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.only(top: 24),
                      itemCount: past.length,
                      itemBuilder: (_, i) => _past(context, past[i], i == 0),
                    ),
            ),
          ),
          Positioned(
            left: 164,
            width: ew,
            top: n + 46,
            bottom: 0,
            child: Fade(
              bottom: true,
              child: next.isEmpty
                  ? Align(alignment: Alignment.topLeft, child: _Ev('', tr(pc.day.isEmpty ? '' : 'No hay nada más por delante'), '', last: true))
                  : ListView.builder(padding: const EdgeInsets.only(bottom: 24), itemCount: next.length, itemBuilder: (_, i) => _next(context, next[i], i == next.length - 1)),
            ),
          ),
          if (side) ...[
            Positioned(left: rx, width: 318, top: 96, child: _pcCards(context)),
            Positioned(left: rx, width: 318, top: n + 62, bottom: 18, child: _rightLow(context)),
          ],
        ]);
      },
    );
  }

  Widget _past(BuildContext context, Map<String, dynamic> e, bool last) {
    final chat = e['kind'] == 'chat';
    Widget? a;
    if (e['undo'] == true) {
      a = Btn('Deshacer', small: true, onTap: () async {
        try {
          final r = await s.client.q('undo');
          if (context.mounted) toast(context, '${r['message']}');
        } catch (_) {}
        await pc.refreshDay();
        await pc.loadSound();
      });
    } else if (chat && e['acts'] != true) {
      a = Btn('Seguir hablando', small: true, onTap: () => widget.onOpen('${e['id']}'));
    }
    return _Ev(
      evHour(e['ts'] as num?),
      '${e['title']}',
      '${e['sub'] ?? ''}',
      last: last,
      action: a,
      pinned: e['pinned'] == true,
      onTap: chat ? () => widget.onOpen('${e['id']}') : null,
      onMenu: !chat
          ? null
          : (at) {
              final c = s.all.where((x) => x['id'] == e['id']).firstOrNull;
              if (c != null) showChatMenu(context, s, c, at: at).then((_) => pc.refreshDay());
            },
    );
  }

  Widget _next(BuildContext context, Map<String, dynamic> e, bool last) {
    final id = '${e['id'] ?? ''}';
    Future<void> then(Future<Object?> f) async {
      try {
        await f;
      } catch (_) {
        if (context.mounted) toast(context, 'No se pudo cambiar');
      }
      await pc.refreshDay();
    }

    Future<Object?> pref(String k, Object v) => s.client.call('settings_set', {'key': k, 'value': v});
    final (Widget? a, VoidCallback? del) = switch ('${e['kind']}') {
      'task' => (CheckDot(key: ValueKey(id), onTap: () => then(s.client.call('task_done', {'id': id, 'done': true}))), () => then(s.client.call('task_del', {'id': id}))),
      'sched' => (KSw(value: e['on'] == true, onChanged: (v) => then(s.client.schedToggle(id, v))), () => then(s.client.schedDel(id))),
      'timer' => (null, () => then(s.client.call('timer_cancel', {'id': id}))),
      'focus' => (null, () => then(pc.focus(0))),
      'summary' => (null, () => then(pref('dailySummary', false))),
      'bedtime' => (KSw(value: true, onChanged: (_) => then(pref('bedtime', ''))), null),
      'nightOff' => (KSw(value: true, onChanged: (_) => then(pref('nightOff', false))), null),
      _ => (null, null),
    };
    return _Ev(nextHour(e['ts'] as num?), nextTitle(e), nextSub(e), last: last, action: a, onDelete: del);
  }

  Widget _pcCards(BuildContext context) {
    final k = K.of(context);
    Widget num(String t, String v) => Expanded(
          child: Glass(
            pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(t), style: ts(13, c: k.mute)),
              const SizedBox(height: 3),
              Text(v, maxLines: 1, style: ts(21, w: FontWeight.w600, c: k.fg, ls: -.42)),
            ]),
          ),
        );
    final disk = pc.day['disk'], mem = pc.memPct;
    return Column(children: [
      Glass(
        pad: const EdgeInsets.fromLTRB(18, 18, 18, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KText('Esta PC', style: ts(15, w: FontWeight.w600, c: k.fg, h: 1.3)),
          const SizedBox(height: 14),
          HSlide(KI.volume, pc.vol, tip: 'Volumen', onChanged: pc.setVol, onEnd: (v) => pc.setVol(v, send: true)),
          const SizedBox(height: 10),
          brightSlide(pc),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [num('Disco libre', disk == null ? '—' : '$disk GB'), const SizedBox(width: 12), num('Memoria', mem == null ? '—' : '$mem %')]),
    ]);
  }

  Widget _rightLow(BuildContext context) {
    final k = K.of(context);
    final w = pc.day['weather'] as Map?, city = '${pc.day['city'] ?? ''}';
    final notes = pc.notes;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        onTap: city.isEmpty ? widget.onCity : null,
        child: Glass(
          pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(children: [
            Text(w == null ? '–°' : '${(w['now_c'] as num?)?.round()}°', style: ts(40, w: FontWeight.w300, c: k.fg, h: 1, ls: -2)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(w == null ? tr(city.isEmpty ? 'Dime tu ciudad' : 'Mirando el cielo') : _sky(w)), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: FontWeight.w500, c: k.fg)),
                Text(tr(w == null ? tr(city.isEmpty ? 'Para ver aquí el tiempo' : city) : 'Mínima ${(w['min'] as num?)?.round()}°, máxima ${(w['max'] as num?)?.round()}°'), style: ts(13, c: k.mute)),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Flexible(
        child: Glass(
          pad: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: KText('Notas', style: ts(15, w: FontWeight.w600, c: k.fg, h: 1.3))),
              IconB(KI.add, tip: 'Añadir una nota', size: 24, iconSize: 18, color: k.mute, onTap: () => addNote(context, s)),
            ]),
            const SizedBox(height: 3),
            if (notes.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10, top: 4), child: KText('Apunta aquí lo que no quieras olvidar', style: ts(14, c: k.mute))),
            if (notes.isNotEmpty)
              Flexible(
                child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                  for (final (i, n) in notes.indexed)
                    HoverRow(
                      last: i == notes.length - 1,
                      onDelete: () async {
                        await s.client.call('note_del', {'id': n['id']});
                        await pc.refreshDay();
                      },
                      child: Text('${n['text']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14, c: k.fg)),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }

  static String _sky(Map w) {
    final t = tr('${w['sky']}'), r = (w['rain'] as num?) ?? 0;
    final wet = RegExp('lluvia|llovizna|tormenta|chubasco|nieve').hasMatch('${w['sky']}');
    if (t.length > 16) return '${t[0].toUpperCase()}${t.substring(1)}';
    return '${t[0].toUpperCase()}${t.substring(1)}${wet ? '' : r >= 40 ? tr(', puede llover') : tr(', sin lluvia')}';
  }

  // ─────────────── Conversación ───────────────

  Widget _talk(BuildContext context, double w, double h, bool side, double rx) {
    final c = widget.chat!;
    final cw = side ? (rx - 420).clamp(300.0, 646.0) : w - 354;
    return Stack(children: [
      Positioned(left: 298, top: 92, child: Btn('Volver al inicio', icon: KI.chevronUp, small: true, onTap: () => widget.onOpen(null))),
      Positioned(
        left: 298 - 40,
        width: cw + 80,
        top: 128,
        bottom: 96 + 32 + 8,
        child: Fade(
          child: ChatFeed(c, enabled: s.online, padding: const EdgeInsets.fromLTRB(40, 16, 40, 34), onPick: (t) {
            text.text = t;
            focus.requestFocus();
          }),
        ),
      ),
      if (side) Positioned(left: rx, width: 318, top: 92, child: ListenableBuilder(listenable: c, builder: (_, __) => _FileCard(s, c.id))),
    ]);
  }
}

/// Oculto mientras la ventana se desbloquea: la hora y la cápsula del bloqueo están llegando a ese mismo sitio.
class _Still extends StatelessWidget {
  const _Still({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<double?>(valueListenable: LockWindow.instance.t, child: child, builder: (_, t, c) => Opacity(opacity: t == null ? 1 : 0, child: c));
}

/// Desvanece el borde de una lista para que no se corte en seco.
class Fade extends StatelessWidget {
  const Fade({super.key, required this.child, this.bottom = false, this.from = 0});
  final Widget child;

  /// Dónde empieza a verse (para que nada pase por debajo de la barra superior).
  final double from;
  final bool bottom;
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          begin: bottom ? Alignment.bottomCenter : Alignment.topCenter,
          end: bottom ? Alignment.topCenter : Alignment.bottomCenter,
          colors: const [Colors.transparent, Colors.black, Colors.black],
          stops: [(from / r.height).clamp(0, 1), ((from + 28) / r.height).clamp(0, 1), 1],
        ).createShader(r),
        child: ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false), child: child),
      );
}

/// Una fila de la línea del tiempo: hora a la izquierda, texto y acción.
class _Ev extends StatefulWidget {
  const _Ev(this.hour, this.title, this.sub, {this.action, this.last = false, this.onTap, this.onMenu, this.onDelete, this.pinned = false});
  final String hour, title, sub;
  final Widget? action;
  final bool last, pinned;
  final VoidCallback? onTap, onDelete;
  final void Function(Offset at)? onMenu;
  @override
  State<_Ev> createState() => _EvState();
}

class _EvState extends State<_Ev> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapDown: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        child: Row(children: [
          SizedBox(width: 86, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(widget.hour, maxLines: 1, style: ts(14, c: k.mute)))),
          const SizedBox(width: 48),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 66),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: widget.last ? Colors.transparent : k.line))),
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (widget.pinned) Padding(padding: const EdgeInsets.only(right: 7), child: KIcon(KI.pin, size: 14, color: k.accent)),
                      Flexible(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, c: k.fg))),
                    ]),
                    if (widget.sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(widget.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, c: k.mute)),
                    ],
                  ]),
                ),
                if (widget.onMenu != null && hover)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Builder(
                      builder: (bc) => IconB(KI.more, tip: 'Opciones', size: 30, onTap: () {
                        final b = bc.findRenderObject() as RenderBox;
                        widget.onMenu!(b.localToGlobal(Offset(0, b.size.height)));
                      }),
                    ),
                  ),
                if (widget.onDelete != null && hover) Padding(padding: const EdgeInsets.only(left: 12), child: IconB(KI.close, tip: 'Quitar', size: 28, iconSize: 15, color: k.mute, onTap: widget.onDelete)),
                if (widget.action != null) Padding(padding: const EdgeInsets.only(left: 20), child: widget.action),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Círculo de tarea pendiente.
class CheckDot extends StatefulWidget {
  const CheckDot({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  State<CheckDot> createState() => _CheckDotState();
}

class _CheckDotState extends State<CheckDot> {
  bool done = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Tooltip(
      message: tr('Marcar como hecha'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: done
              ? null
              : () {
                  setState(() => done = true);
                  Future<void>.delayed(Duration(milliseconds: motionOn ? 320 : 0), widget.onTap);
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 24,
            height: 24,
            decoration: BoxDecoration(shape: BoxShape.circle, color: done ? k.accent : Colors.transparent, border: Border.all(color: done ? k.accent : k.mute, width: 1.7)),
            child: done ? KIcon(KI.check, size: 14, color: k.onMet) : null,
          ),
        ),
      ),
    );
  }
}

/// Fila de lista que enseña «borrar» al pasar el ratón.
class HoverRow extends StatefulWidget {
  const HoverRow({super.key, required this.child, required this.onDelete, this.last = false});
  final Widget child;
  final VoidCallback onDelete;
  final bool last;
  @override
  State<HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<HoverRow> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: widget.last ? Colors.transparent : k.line))),
        child: Row(children: [
          Expanded(child: widget.child),
          if (hover) IconB(KI.trash, tip: 'Borrar', size: 26, iconSize: 15, color: k.mute, onTap: widget.onDelete),
        ]),
      ),
    );
  }
}

/// Deslizador de brillo (apagado si la pantalla no deja cambiarlo).
Widget brightSlide(PcState pc) => Tooltip(
      message: pc.brightOk || !pc.soundLoaded ? '' : tr('Esta pantalla no deja cambiar el brillo desde la PC'),
      child: Opacity(
        opacity: pc.brightOk || !pc.soundLoaded ? 1 : .4,
        child: HSlide(KI.sun, pc.bright, tip: 'Brillo', onChanged: pc.brightOk ? pc.setBright : null, onEnd: (v) => pc.setBright(v, send: true)),
      ),
    );

Future<void> addNote(BuildContext context, Session s) async {
  final t = await askText(context, 'Nueva nota', hint: 'Escribe lo que no quieras olvidar', ok: 'Guardar', lines: 4);
  if (t == null || t.isEmpty) return;
  try {
    await s.client.call('note_add', {'text': t.length > 1000 ? t.substring(0, 1000) : t});
    await s.pc.refreshDay();
  } catch (_) {
    if (context.mounted) toast(context, 'No se pudo guardar');
  }
}

/// Pide un texto en un cuadro pequeño.
Future<String?> askText(BuildContext context, String title, {String hint = '', String ok = 'Guardar', String initial = '', int lines = 1, int max = 1000}) async {
  final ctl = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => KDialog(
      title: Text(tr(title)),
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: ctl,
          autofocus: true,
          minLines: lines,
          maxLines: lines == 1 ? 1 : 8,
          maxLength: max,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          decoration: InputDecoration(hintText: tr(hint)),
          onSubmitted: lines == 1 ? (v) => Navigator.pop(ctx, v) : null,
        ),
      ),
      actions: [Btn('Cancelar', onTap: () => Navigator.pop(ctx)), Btn(ok, kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, ctl.text))],
    ),
  );
  Future<void>.delayed(const Duration(seconds: 1), ctl.dispose);
  return r?.trim();
}

/// Tarjeta del archivo del que se habla en la conversación.
class _FileCard extends StatelessWidget {
  const _FileCard(this.s, this.chatId);
  final Session s;
  final String chatId;

  File? _file() {
    final log = s.host?.actionLog.recent.value ?? const [];
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '';
    for (final e in log.reversed) {
      if (e['chatId'] != chatId || e['ok'] != true) continue;
      final raw = e['raw'];
      for (final v in [if (raw is Map) ...raw.values, e['message']]) {
        final m = RegExp(r'[^"<>|*?\n]+\.[A-Za-z0-9]{2,5}$').firstMatch('$v'.trim())?[0];
        if (m == null) continue;
        var p = m.trim();
        // Rutas relativas a las carpetas del usuario («Downloads/contrato.pdf»).
        for (final (rx, to) in const [('descargas|downloads', 'Downloads'), ('documentos|documents', 'Documents'), ('escritorio|desktop', 'Desktop')]) {
          p = p.replaceFirstMapped(RegExp('^($rx)[\\\\/]', caseSensitive: false), (_) => '$home/$to/');
        }
        if (!RegExp(r'^([A-Za-z]:|/)').hasMatch(p)) continue;
        final f = File(p);
        if (f.existsSync()) return f;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final f = _file();
    if (f == null) return const SizedBox.shrink();
    final k = K.of(context);
    final st = f.statSync(), name = f.path.split(RegExp(r'[\\/]')).last;
    final img = RegExp(r'\.(png|jpe?g|webp|bmp|gif)$', caseSensitive: false).hasMatch(name);
    return Appear(
      child: Glass(
        pad: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 250,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: k.q, borderRadius: BorderRadius.circular(12)),
            child: img ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(f, fit: BoxFit.contain, cacheWidth: 600)) : const _Sheet(),
          ),
          const SizedBox(height: 16),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w600, c: k.fg)),
          Text('${sizeText(st.size)}, ${hhmmFull(st.modified.millisecondsSinceEpoch)}', style: ts(13, c: k.mute)),
          const SizedBox(height: 14),
          Btn('Abrir', wide: true, onTap: () {
            if (Platform.isWindows) {
              Process.run('rundll32', ['url.dll,FileProtocolHandler', f.path]);
            } else {
              Process.run(Platform.isMacOS ? 'open' : 'xdg-open', [f.path]);
            }
          }),
        ]),
      ),
    );
  }
}

/// Hoja de papel dibujada (vista de un documento).
class _Sheet extends StatelessWidget {
  const _Sheet();
  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        height: 204,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), boxShadow: const [BoxShadow(color: Color(0x240F1922), blurRadius: 10, offset: Offset(0, 2))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final w in const [80, 100, 94, 60, 0, 100, 88, 100, 72, 0, 100, 50])
            Container(width: 114 * w / 100, height: 4, margin: const EdgeInsets.only(bottom: 7), decoration: BoxDecoration(color: const Color(0xFFCCD4DA), borderRadius: BorderRadius.circular(2))),
        ]),
      );
}
