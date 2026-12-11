import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Una entrada del buscador.
class Cmd {
  const Cmd(this.title, this.icon, this.run, {this.sub = '', this.keys = ''});
  final String title, sub, keys;
  final KIconData icon;
  final FutureOr<void> Function() run;
}

String _norm(String s) {
  const a = 'áéíóúüñ', b = 'aeiouun';
  final o = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = a.indexOf(ch);
    o.write(i >= 0 ? b[i] : ch);
  }
  return o.toString();
}

/// Buscador (Ctrl+K): modos, lo que viene, conversaciones y ajustes en la misma lista. Enter abre lo elegido
/// o, si no hay nada, se lo pide a Kairo.
Future<void> showPalette(BuildContext context, List<Cmd> cmds, Future<void> Function(String text) ask,
        {List<Cmd> start = const [], Future<List<Cmd>> Function(String q)? more}) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('Cerrar'),
      barrierColor: const Color(0x9E020408),
      transitionDuration: Duration(milliseconds: motionOn ? 200 : 0),
      transitionBuilder: (_, a, __, child) => FadeTransition(
          opacity: a, child: ScaleTransition(scale: Tween(begin: .985, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child)),
      pageBuilder: (ctx, _, __) => _Spot(cmds, ask, start, more),
    );

class _Spot extends StatefulWidget {
  const _Spot(this.cmds, this.ask, this.start, this.more);
  final List<Cmd> cmds, start;
  final Future<void> Function(String) ask;
  final Future<List<Cmd>> Function(String q)? more;
  @override
  State<_Spot> createState() => _SpotState();
}

class _SpotState extends State<_Spot> {
  final ctl = TextEditingController();
  final scroll = ScrollController();
  int sel = 0;
  List<Cmd> extra = [];
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    ctl.dispose();
    scroll.dispose();
    super.dispose();
  }

  List<Cmd> _filter() {
    final q = _norm(ctl.text.trim());
    if (q.isEmpty) return widget.start.isEmpty ? widget.cmds : widget.start;
    final words = q.split(RegExp(r'\s+'));
    final l = widget.cmds.where((c) {
      final t = _norm('${c.title} ${c.sub} ${c.keys}');
      return words.every(t.contains);
    }).toList()
      // Primero lo que empieza por lo escrito.
      ..sort((a, b) => (_norm(a.title).startsWith(q) ? 0 : 1) - (_norm(b.title).startsWith(q) ? 0 : 1));
    return [...l.take(7), ...extra];
  }

  void _changed(String v) {
    setState(() {
      sel = 0;
      extra = [];
    });
    _t?.cancel();
    if (v.trim().length < 2 || widget.more == null) return;
    _t = Timer(const Duration(milliseconds: 220), () async {
      final r = await widget.more!(v);
      if (mounted && ctl.text == v) setState(() => extra = r);
    });
  }

  Future<void> _go([Cmd? c]) async {
    final t = ctl.text.trim();
    Navigator.pop(context);
    if (c != null) {
      await c.run();
    } else if (t.isNotEmpty) {
      await widget.ask(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final l = _filter(), q = ctl.text.trim();
    final total = l.length + (q.isEmpty ? 0 : 1);
    if (sel >= total) sel = 0;
    final top = (MediaQuery.sizeOf(context).height * .19).clamp(40.0, 170.0);
    void step(int d) {
      setState(() => sel = total == 0 ? 0 : (sel + d + total) % total);
      if (scroll.hasClients) {
        scroll.animateTo((sel * 52.0 - 156).clamp(0, scroll.position.maxScrollExtent), duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
      }
    }

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: top, left: 20, right: 20, bottom: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Glass(
            kind: GlassKind.bar,
            radius: 26,
            clip: true,
            child: Material(
              type: MaterialType.transparency,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  height: 66,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.line))),
                  child: Row(children: [
                    KIcon(KI.search, size: 22, color: k.mute),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Focus(
                        onKeyEvent: (_, e) {
                          if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
                          if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
                            step(1);
                            return KeyEventResult.handled;
                          }
                          if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
                            step(-1);
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: TextField(
                          controller: ctl,
                          autofocus: true,
                          style: ts(21, c: k.fg),
                          cursorWidth: 1.6,
                          decoration: InputDecoration(
                            hintText: tr('Buscar'),
                            hintStyle: ts(21, c: k.mute),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: _changed,
                          onSubmitted: (_) => _go(sel < l.length ? l[sel] : null),
                        ),
                      ),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    controller: scroll,
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      for (final (i, c) in l.indexed) _row(k, i, c.icon, c.title, c.sub, () => _go(c)),
                      if (q.isNotEmpty) ...[
                        if (l.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Divider(color: k.line)),
                        _row(k, l.length, KI.arrowUp, '${tr('Pedírselo a Kairo')}: «$q»', '', _go, ask: true),
                      ],
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(K k, int i, KIconData icon, String t, String sub, VoidCallback on, {bool ask = false}) {
    final s = i == sel;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: on,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: s ? down(k.met) : null),
          child: Row(children: [
            KIcon(icon, size: 20, color: s ? k.onMet : (ask ? k.accent : k.fg)),
            const SizedBox(width: 14),
            Expanded(child: Text(tr(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, c: s ? k.onMet : k.fg))),
            if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 12), child: Text(tr(sub), style: ts(13, c: s ? k.onMet : k.mute))),
          ]),
        ),
      ),
    );
  }
}
