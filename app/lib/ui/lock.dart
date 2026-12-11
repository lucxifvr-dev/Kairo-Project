import 'dart:async';
import 'dart:io';
import 'dart:ui' show lerpDouble, PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/legacy.dart' show windowManager;
import '../net/host.dart' show hostHealth;
import '../prefs.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'mini.dart';
import 'pc.dart' show Clock;
import 'titlebar.dart';
import 'tray.dart' show KTray;

/// Ventana de bloqueo de la PC: pequeña y centrada. Al acertar el PIN crece hasta su tamaño mientras la hora, la línea
/// y la cápsula viajan a su sitio en «El día».
class LockWindow {
  LockWindow._();
  static final instance = LockWindow._();

  /// null = sin bloqueo; 0 = bloqueada; de 0 a 1 = abriéndose.
  final t = ValueNotifier<double?>(null);
  static const curve = Cubic(.32, .72, 0, 1);

  bool _started = false, _locked = false, _wasMax = false;
  Rect? _bounds;
  int _run = 0;

  static bool get _desk => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  void start() {
    if (_started || !_desk) return;
    _started = true;
    if (Guard.instance.locked) {
      // Kairo nació bloqueado: la ventana ya es pequeña (setupWindow).
      _locked = true;
      _wasMax = smallScreen;
      t.value = 0;
    }
    Guard.instance.addListener(_sync);
  }

  void _sync() {
    final l = Guard.instance.locked;
    if (l == _locked) return;
    _locked = l;
    unawaited(l ? _shrink() : _grow());
  }

  static Rect _screen() {
    final d = PlatformDispatcher.instance.displays.first;
    final r = d.devicePixelRatio;
    if (Platform.isWindows) {
      final w = KTray.workArea();
      return Rect.fromLTRB(w.left / r, w.top / r, w.right / r, w.bottom / r);
    }
    return Offset.zero & (d.size / r);
  }

  static Rect _center(Size s) => Rect.fromCenter(center: _screen().center, width: s.width, height: s.height);

  /// Cambia el tamaño de la ventana sin que se vea: se desvanece, se coloca y, ya dibujada, vuelve a aparecer.
  Future<void> _swap(int run, Future<void> Function() move) async {
    if (motionOn) await _fade(run, 1, 0, 110);
    if (run != _run) return;
    await windowManager.setOpacity(0);
    await move();
    // Un par de cuadros para que el contenido esté listo a su tamaño nuevo.
    for (var i = 0; i < 3; i++) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  Future<void> _fade(int run, double a, double b, int ms) async {
    final w = Stopwatch()..start();
    while (run == _run && w.elapsedMilliseconds < ms) {
      await windowManager.setOpacity(a + (b - a) * (w.elapsedMilliseconds / ms));
      await Future<void>.delayed(const Duration(milliseconds: 12));
    }
    if (run == _run) await windowManager.setOpacity(b);
  }

  Future<void> _shrink() async {
    final run = ++_run;
    if (MiniMode.instance.active.value) await MiniMode.instance.exit();
    final seen = await windowManager.isVisible();
    _wasMax = await windowManager.isMaximized();
    Future<void> move() async {
      t.value = 0;
      if (_wasMax) await windowManager.unmaximize();
      _bounds = await windowManager.getBounds();
      await windowManager.setMinimumSize(const Size(400, 300));
      await windowManager.setBounds(_center(lockSize));
    }

    if (!seen) return move();
    await _swap(run, move);
    await _fade(run, 0, 1, motionOn ? 180 : 0);
  }

  /// La ventana pasa a su tamaño mientras está oculta y aparece con el bloqueo en el centro; desde ahí la hora, la línea
  /// y la cápsula viajan a su sitio. Todo ocurre dentro de la ventana, así que va fluido en cualquier PC.
  Future<void> _grow() async {
    final run = ++_run;
    final to = _wasMax ? _screen() : (_bounds ?? _center(winSize));
    t.value = .0001; // el campo del PIN ya no acepta nada
    await _swap(run, () async {
      await windowManager.setMinimumSize(winMin);
      await windowManager.setBounds(to);
      if (_wasMax) await windowManager.maximize();
    });
    if (run != _run) return;
    if (motionOn) {
      unawaited(_fade(run, 0, 1, 200));
      await Future<void>.delayed(const Duration(milliseconds: 90));
      const ms = 820;
      final w = Stopwatch()..start();
      while (run == _run && w.elapsedMilliseconds < ms) {
        t.value = curve.transform(w.elapsedMilliseconds / ms).clamp(.0001, 1);
        WidgetsBinding.instance.scheduleFrame();
        await WidgetsBinding.instance.endOfFrame;
      }
    }
    if (run != _run) return;
    await windowManager.setOpacity(1);
    t.value = null;
  }
}

/// Pantalla de bloqueo: PIN en la PC, huella en el móvil.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key});
  @override
  Widget build(BuildContext context) {
    // Va por encima del navegador: necesita su propio Overlay para los globos de ayuda y el cursor.
    return Overlay(initialEntries: [OverlayEntry(builder: (_) => Platform.isAndroid ? const _PhoneLock() : const _DeskLock())]);
  }
}

class _DeskLock extends StatefulWidget {
  const _DeskLock();
  @override
  State<_DeskLock> createState() => _DeskLockState();
}

class _DeskLockState extends State<_DeskLock> with SingleTickerProviderStateMixin {
  final ctl = TextEditingController();
  final focus = FocusNode();
  late final shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  String? err;
  bool busy = false;

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    shake.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (busy || ctl.text.isEmpty) return;
    busy = true;
    final e = await Guard.instance.checkPin(ctl.text);
    busy = false;
    if (!mounted) return;
    if (e != null) {
      ctl.clear();
      if (motionOn) unawaited(shake.forward(from: 0));
      focus.requestFocus();
    }
    setState(() => err = e);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ValueListenableBuilder<double?>(
        valueListenable: LockWindow.instance.t,
        builder: (context, tv, _) => LayoutBuilder(builder: (context, c) {
          final t = tv ?? 1.0, w = c.maxWidth, h = c.maxHeight, sc = Prefs.instance.uiScale;
          double l(double a, double b) => lerpDouble(a, b, t)!;
          final vw = w / sc, side = vw >= 1180;
          final n = l(h / 2, (h / sc * .52).roundToDouble() * sc);
          final sayW = (side ? (vw - 374 - 396).clamp(300.0, 670.0) : vw - 330) * sc;
          final ch = l(58, 64 * sc), fs = l(104, 52 * sc);
          final veil = 1 - ((t - .5) / .5).clamp(0.0, 1.0), fade = (1 - t * 3).clamp(0.0, 1.0);
          return Stack(children: [
            // El fondo se aparta al final y deja ver «El día».
            Positioned.fill(child: IgnorePointer(ignoring: t > 0, child: Opacity(opacity: veil, child: const KBg(child: SizedBox.expand())))),
            if (t == 0) const Positioned.fill(child: KTitleBar()),
            Positioned(left: 0, right: 0, top: n, bottom: 0, child: Opacity(opacity: veil, child: DecoratedBox(decoration: BoxDecoration(color: k.next, border: Border(top: BorderSide(color: k.nextLine)))))),
            Positioned(
              left: l(0, 50 * sc),
              width: l(w, 200 * sc),
              top: n - l(178, 66 * sc),
              child: Align(
                alignment: Alignment.lerp(Alignment.center, Alignment.centerRight, t)!,
                heightFactor: 1,
                child: Clock((_, x) => Text(x, maxLines: 1, softWrap: false, style: ts(fs, w: FontWeight.w300, c: k.fg, h: 1, ls: -fs * .045))),
              ),
            ),
            Positioned(left: l(0, 50 * sc), right: l(0, 56 * sc), top: n - 1, child: const NowLine()),
            AnimatedBuilder(
              animation: shake,
              builder: (_, child) => Positioned(
                left: l((w - 320) / 2, 274 * sc) + (shake.isAnimating ? 10 * (1 - shake.value) * ((shake.value * 8).floor().isEven ? 1 : -1) : 0),
                width: l(320, sayW),
                top: n - ch / 2,
                height: ch,
                child: child!,
              ),
              child: Glass(
                kind: GlassKind.bar,
                radius: ch / 2,
                pad: EdgeInsets.fromLTRB(l(20, 26 * sc), 0, l(8, 10 * sc), 0),
                child: Opacity(
                  opacity: fade,
                  child: Row(children: [
                    KIcon(KI.lock, size: 18, color: k.mute),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: ctl,
                        focusNode: focus,
                        autofocus: true,
                        obscureText: true,
                        enabled: t == 0,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                        style: ts(16, c: k.fg, ls: ctl.text.isEmpty ? 0 : 2),
                        decoration: InputDecoration(
                          hintText: tr('Escribe tu PIN'),
                          hintStyle: ts(16, c: k.mute),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                        ),
                        onChanged: (_) => setState(() => err = null),
                        onSubmitted: (_) => _go(),
                      ),
                    ),
                    IconB(KI.arrowUp, tip: 'Desbloquear', size: 42, iconSize: 19, metal: true, onTap: _go),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: n + 60,
              child: Opacity(
                opacity: fade,
                child: ValueListenableBuilder<Map<String, Object?>>(
                  valueListenable: hostHealth,
                  builder: (_, hh, __) => Text(tr(
                    err ?? (((hh['phones'] as List?) ?? const []).isEmpty ? '' : tr('El móvil sigue conectado'))),
                    textAlign: TextAlign.center,
                    style: ts(14.5, c: err == null ? k.mute : k.bad),
                  ),
                ),
              ),
            ),
            if (Platform.isWindows && t == 0) const Positioned(right: 0, top: 0, height: 60, child: KCaption(only: true)),
          ]);
        }),
      ),
    );
  }
}

class _PhoneLock extends StatefulWidget {
  const _PhoneLock();
  @override
  State<_PhoneLock> createState() => _PhoneLockState();
}

class _PhoneLockState extends State<_PhoneLock> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
  }

  Future<void> _bio() async {
    if (await Guard.instance.verify(context, 'Desbloquear Kairo', force: true)) Guard.instance.unlock();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Material(
      type: MaterialType.transparency,
      child: KBg(
        child: LayoutBuilder(builder: (_, c) {
          final n = c.maxHeight * .48;
          return Stack(children: [
            Positioned(left: 0, right: 0, top: n, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: k.next, border: Border(top: BorderSide(color: k.nextLine))))),
            Positioned(left: 0, right: 0, top: n - 170, child: Clock((_, t) => Text(t, textAlign: TextAlign.center, style: ts(92, w: FontWeight.w300, c: k.fg, h: 1, ls: -4.1)))),
            Positioned(left: 0, right: 0, top: n - 1, child: const NowLine()),
            Positioned(
              left: 40,
              right: 40,
              top: n - 30,
              child: GestureDetector(
                onTap: _bio,
                child: Glass(
                  kind: GlassKind.bar,
                  radius: 30,
                  height: 60,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [KIcon(KI.fingerprint, size: 24, color: k.accent), const SizedBox(width: 12), KText('Entrar con la huella', style: ts(17, w: FontWeight.w500, c: k.fg))]),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}
