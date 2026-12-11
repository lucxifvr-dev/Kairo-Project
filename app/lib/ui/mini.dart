import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart' show windowManager;
import 'app.dart' show Session;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'now_playing.dart';
import 'pc.dart';
import 'titlebar.dart' show winMin;
import 'winshape.dart';

/// Modo mini: Kairo se encoge a una ventanita flotante (siempre encima) con la hora, lo que viene y lo que suena.
/// Se arrastra desde cualquier parte y se vuelve al tamaño normal con el botón ⤢ o doble clic.
class MiniMode {
  MiniMode._();
  static final instance = MiniMode._();
  final active = ValueNotifier<bool>(false);
  Session? session;
  Rect? _bounds;
  bool _wasMax = false;

  Future<void> enter() async {
    if (active.value || !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
    _wasMax = await windowManager.isMaximized();
    if (_wasMax) await windowManager.unmaximize();
    _bounds = await windowManager.getBounds();
    final d = PlatformDispatcher.instance.displays.first;
    final w = d.size / d.devicePixelRatio;
    final size = Size(_w, _h(false));
    _edge = Offset(w.width - 16, w.height - 60);
    active.value = true;
    await windowManager.setMinimumSize(const Size(240, 70));
    await windowManager.setAlwaysOnTop(true);
    // Abajo a la derecha, por encima de la barra de tareas.
    await windowManager.setBounds(Rect.fromLTWH(_edge.dx - size.width, _edge.dy - size.height, size.width, size.height));
    _round();
  }

  static const _w = 380.0;
  // Windows reserva unos 8 px abajo y a los lados para el marco invisible: se suman para que nada quede cortado.
  static double _h(bool music) => (music ? 164.0 : 79.0) + (Platform.isWindows ? 8 : 0);
  Offset _edge = Offset.zero;

  void _round() => Future<void>.delayed(const Duration(milliseconds: 80), () => active.value ? roundWindow(20) : null);

  /// Con música la ventanita crece hacia arriba; sin música se encoge.
  Future<void> fit(bool music) async {
    if (!active.value) return;
    final b = await windowManager.getBounds();
    final h = _h(music);
    await windowManager.setBounds(Rect.fromLTWH(b.left, b.bottom - h, b.width, h));
    _round();
  }

  Future<void> exit() async {
    if (!active.value) return;
    active.value = false;
    roundWindow(0);
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setMinimumSize(winMin);
    final b = _bounds;
    if (b != null) await windowManager.setBounds(b);
    if (_wasMax) await windowManager.maximize();
  }
}

class MiniView extends StatefulWidget {
  const MiniView({super.key});
  @override
  State<MiniView> createState() => _MiniViewState();
}

class _MiniViewState extends State<MiniView> {
  bool hover = false, _music = false;
  PcState? get pc => MiniMode.instance.session?.pc;

  @override
  void initState() {
    super.initState();
    pc?.addListener(_fit);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  /// Con música la ventanita crece hacia arriba; sin música se encoge.
  void _fit() {
    final m = pc?.playing == true;
    if (m == _music) return;
    _music = m;
    MiniMode.instance.fit(m);
  }

  @override
  void dispose() {
    pc?.removeListener(_fit);
    super.dispose();
  }

  /// A la derecha de la hora: la concentración, lo siguiente del día o cómo va la PC.
  (String, String) _side() {
    final p = pc;
    if (p == null) return ('', '');
    if (p.focusLeft > 0) return ('Concentración', 'quedan ${p.focusLeft} min');
    final soon = p.next.where((e) => e['ts'] is num && (e['ts'] as num) - DateTime.now().millisecondsSinceEpoch < 3600000 * 2).firstOrNull;
    if (soon != null) return ('${soon['title']}', nextHour(soon['ts'] as num));
    final cpu = p.stats?['cpu_percent'];
    return cpu == null ? ('', '') : ('Procesador $cpu %', 'Memoria ${p.memPct ?? 0} %');
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Material(
      type: MaterialType.transparency,
      child: MouseRegion(
        onEnter: (_) => setState(() => hover = true),
        onExit: (_) => setState(() => hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => windowManager.startDragging(),
          onDoubleTap: MiniMode.instance.exit,
          child: KBg(
            small: true,
            child: ListenableBuilder(
              listenable: pc ?? ValueNotifier(0),
              builder: (context, _) {
                final (a, b) = _side();
                return ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 164,
                    maxHeight: 164,
                    child: Stack(children: [
                      Positioned(
                        left: 22,
                        right: 22,
                        top: 0,
                        height: 78,
                        child: Row(children: [
                          Expanded(child: Clock((_, t) => Text(t, maxLines: 1, style: ts(38, w: FontWeight.w300, c: k.fg, ls: -1.7)))),
                          if (hover)
                            GestureDetector(
                              onTap: MiniMode.instance.exit,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(shape: BoxShape.circle, color: k.q),
                                child: KIcon(KI.winMaximize, size: 16, color: k.ink2),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 170),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text(tr(a), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, c: k.mute)),
                                Text(b, maxLines: 1, style: ts(14, w: FontWeight.w600, c: k.fg)),
                              ]),
                            ),
                        ]),
                      ),
                      const Positioned(left: 0, right: 0, top: 77, child: NowLine()),
                      if (pc?.playing == true)
                        Positioned(
                          left: 18,
                          right: 22,
                          top: 79,
                          height: 85,
                          // Sin globos de ayuda: esta ventanita no tiene sitio para ellos.
                          child: TooltipVisibility(visible: false, child: _Ov(child: MusicRow(pc!.music!, cover: 50, radius: 12, titleSize: 15, controls: hover, onControl: pc!.media))),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Los botones llevan globo de ayuda y piden un Overlay: se les da uno propio.
class _Ov extends StatelessWidget {
  const _Ov({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Overlay.wrap(child: child);
}
