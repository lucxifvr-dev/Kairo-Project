import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';
import 'icons.dart';
import 'kit.dart';

/// Configura la ventana de Windows sin la barra de título del sistema.
Future<void> setupWindow() async {
  if (!Platform.isWindows) return;
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      title: 'Kairo',
      size: Size(1200, 700),
      minimumSize: Size(900, 560),
      center: true,
      backgroundColor: Color(0xFF0B0908),
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      // Nunca más grande que la pantalla: en pantallas pequeñas se abre maximizada.
      final ph = WidgetsBinding.instance.platformDispatcher.displays.first;
      final logical = ph.size / ph.devicePixelRatio;
      if (logical.height < 760 || logical.width < 1240) await windowManager.maximize();
      await windowManager.show();
      await windowManager.focus();
    },
  );
}

/// Barra de título propia: sin logo ni nombre (guía UI), integrada con el tema.
/// Arrastrar mueve la ventana; doble clic maximiza/restaura.
class KTitleBar extends StatefulWidget {
  const KTitleBar({super.key});
  @override
  State<KTitleBar> createState() => _KTitleBarState();
}

class _KTitleBarState extends State<KTitleBar> with WindowListener {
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
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      height: 32,
      decoration: BoxDecoration(color: k.s1, border: Border(bottom: BorderSide(color: k.line))),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => windowManager.startDragging(),
            onDoubleTap: () async => max ? windowManager.unmaximize() : windowManager.maximize(),
            child: const SizedBox.expand(),
          ),
        ),
        _Cap(KI.minus, 'Minimizar', windowManager.minimize),
        _Cap(max ? KI.winRestore : KI.winMaximize, max ? 'Restaurar' : 'Maximizar',
            () async => max ? windowManager.unmaximize() : windowManager.maximize(), small: max),
        _Cap(KI.close, 'Cerrar', windowManager.close, close: true),
      ]),
    );
  }
}

class _Cap extends StatefulWidget {
  const _Cap(this.icon, this.tip, this.onTap, {this.close = false, this.small = false});
  final KIconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool close, small;
  @override
  State<_Cap> createState() => _CapState();
}

class _CapState extends State<_Cap> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 46,
          height: 32,
          color: hover ? (widget.close ? k.accent : k.s2) : Colors.transparent,
          child: KIcon(widget.icon, size: widget.small ? 13 : 16, color: hover && widget.close ? Colors.white : k.dim),
        ),
      ),
    );
  }
}
