import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Tamaño de la ventana y mínimo permitido.
const winSize = Size(1296, 810), winMin = Size(940, 600), lockSize = Size(820, 540);

/// ¿Pantalla pequeña? Entonces la ventana se abre maximizada.
bool get smallScreen {
  final d = WidgetsBinding.instance.platformDispatcher.displays.first;
  final l = d.size / d.devicePixelRatio;
  return l.height < 860 || l.width < 1340;
}

/// Configura la ventana sin la barra de título del sistema. Si Kairo está bloqueado, nace pequeña y centrada.
Future<void> setupWindow({bool hidden = false}) async {
  if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) return;
  await windowManager.ensureInitialized();
  final locked = Guard.instance.locked;
  // Nunca más grande que la pantalla (contando la barra de tareas).
  final ds = WidgetsBinding.instance.platformDispatcher.displays.first;
  final scr = ds.size / ds.devicePixelRatio;
  final fitted = Size(winSize.width.clamp(0, scr.width - 40), winSize.height.clamp(0, scr.height - 80));
  await windowManager.waitUntilReadyToShow(
    WindowOptions(
      title: 'Kairo',
      size: locked ? lockSize : fitted,
      minimumSize: locked ? const Size(400, 300) : winMin,
      center: true,
      backgroundColor: const Color(0xFF0A0D14),
      // Barra propia solo en Windows; en Linux y macOS se usa la del sistema (botones nativos).
      titleBarStyle: Platform.isWindows ? TitleBarStyle.hidden : TitleBarStyle.normal,
    ),
    () async {
      if (hidden) return; // arranque con Windows o desde el guardián: solo en la bandeja
      await windowManager.show();
      if (!locked && smallScreen) {
        await windowManager.maximize();
        // A veces Windows ignora la primera orden si la ventana aún se está enseñando.
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!await windowManager.isMaximized()) await windowManager.maximize();
      }
      await windowManager.focus();
    },
  );
}

/// Zona superior que mueve la ventana al arrastrar y la maximiza con doble clic. El contenido va encima.
class KTitleBar extends StatelessWidget {
  const KTitleBar({super.key, this.child});
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows) return child ?? const SizedBox.shrink();
    return Stack(fit: StackFit.expand, children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => windowManager.startDragging(),
        onDoubleTap: () async => await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize(),
      ),
      ?child,
    ]);
  }
}

/// Botones de Windows: minimizar, maximizar y cerrar.
class KCaption extends StatefulWidget {
  const KCaption({super.key, this.only});

  /// Solo cerrar (ventana de bloqueo).
  final bool? only;
  @override
  State<KCaption> createState() => _KCaptionState();
}

class _KCaptionState extends State<KCaption> with WindowListener {
  bool max = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) => mounted ? setState(() => max = v) : null);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => max = true);
  @override
  void onWindowUnmaximize() => setState(() => max = false);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        _Cap(KI.minus, 'Minimizar', windowManager.minimize),
        if (widget.only != true)
          _Cap(max ? KI.winRestore : KI.winMaximize, max ? 'Restaurar' : 'Maximizar', () async => max ? windowManager.unmaximize() : windowManager.maximize()),
        _Cap(KI.close, 'Cerrar', windowManager.close, close: true),
      ]);
}

class _Cap extends StatefulWidget {
  const _Cap(this.icon, this.tip, this.onTap, {this.close = false});
  final KIconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool close;
  @override
  State<_Cap> createState() => _CapState();
}

class _CapState extends State<_Cap> {
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Semantics(
      button: true,
      label: tr(widget.tip),
      child: MouseRegion(
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 44,
            height: 60,
            color: Colors.transparent,
            child: KIcon(widget.icon, size: 15, color: k.ink2),
          ),
        ),
      ),
    );
  }
}
