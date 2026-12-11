import 'dart:ffi' hide Size;
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
// ignore: deprecated_member_use
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart' show windowManager, WindowListener;
import '../actions/actions.dart' as act;
import '../net/host.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'mini.dart';
import 'titlebar.dart' show smallScreen, winMin;
import 'vis.dart';
import 'winshape.dart';

/// Icono en la bandeja del sistema (junto al reloj). Cerrar la ventana deja Kairo en segundo plano:
/// el móvil necesita que el anfitrión siga funcionando.
///
/// El menú del clic derecho NO es el nativo de Windows (no se puede decorar): la propia ventana de
/// Kairo se convierte un momento en un menú pequeño con el diseño de la app, junto al reloj.
class KTray with TrayListener, WindowListener {
  KTray._();
  static final instance = KTray._();
  HostServer? _h;
  bool _ready = false;
  final hiddenOnce = ValueNotifier<bool>(false);

  /// true mientras la ventana está mostrando el menú de la bandeja.
  final menuOpen = ValueNotifier<bool>(false);
  Rect? _bounds; // tamaño y posición de la ventana antes de abrir el menú
  bool _wasVisible = false, _wasMax = false;
  DateTime _openedAt = DateTime(2000);

  /// Alto según las opciones visibles («Bloquear» solo aparece con PIN).
  static Size get menuSize => Size(280, Guard.instance.hasPin ? 262 : 225);

  Future<void> init(HostServer h) async {
    if (_ready || !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
    _ready = true;
    _h = h;
    try {
      await trayManager.setIcon(Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
      if (!Platform.isLinux) await trayManager.setToolTip('Kairo · anfitrión activo');
      // Linux y macOS: menú nativo del sistema (el menú con diseño propio usa funciones de Windows).
      if (!Platform.isWindows) await _nativeMenu();
      trayManager.addListener(this);
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> _show() async {
    await windowManager.setSkipTaskbar(false);
    await windowManager.show();
    unawaited(Vis.check());
    // En pantallas pequeñas, maximizada (como al arrancar); en modo mini no.
    if (!MiniMode.instance.active.value && !Guard.instance.locked && smallScreen) await windowManager.maximize();
    await windowManager.focus();
  }

  Future<void> _nativeMenu() => trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'open', label: 'Abrir Kairo'),
        MenuItem(key: 'mini', label: 'Modo mini'),
        MenuItem.separator(),
        MenuItem(key: 'screen', label: act.Actions.screenEnabled.value ? 'Desactivar control de pantalla' : 'Activar control de pantalla'),
        MenuItem(key: 'panic', label: 'Detener todo ahora'),
        if (Guard.instance.hasPin) MenuItem(key: 'lock', label: 'Bloquear Kairo'),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: 'Salir de Kairo'),
      ]));

  @override
  void onTrayMenuItemClick(MenuItem item) async {
    await action(item.key ?? '');
    if (!Platform.isWindows) await _nativeMenu();
  }

  @override
  void onTrayIconMouseDown() => menuOpen.value ? closeMenu() : _show();

  @override
  void onTrayIconRightMouseDown() => Platform.isWindows ? openMenu() : trayManager.popUpContextMenu();

  static final _u = DynamicLibrary.open('user32.dll');
  static final _getCursor = _u.lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>('GetCursorPos');
  static final _keyState = _u.lookupFunction<Int16 Function(Int32), int Function(int)>('GetAsyncKeyState');
  static final _spi = _u.lookupFunction<Int32 Function(Uint32, Uint32, Pointer<Int32>, Uint32), int Function(int, int, Pointer<Int32>, int)>('SystemParametersInfoW');

  /// Posición del puntero en píxeles físicos.
  static Offset _cursor() {
    final p = calloc<Int32>(2);
    try {
      _getCursor(p);
      return Offset(p[0].toDouble(), p[1].toDouble());
    } finally {
      calloc.free(p);
    }
  }

  /// Zona de trabajo (pantalla sin la barra de tareas) en píxeles físicos.
  static Rect workArea() {
    final p = calloc<Int32>(4);
    try {
      _spi(0x0030 /* SPI_GETWORKAREA */, 0, p, 0);
      return Rect.fromLTRB(p[0].toDouble(), p[1].toDouble(), p[2].toDouble(), p[3].toDouble());
    } finally {
      calloc.free(p);
    }
  }

  Timer? _watch;

  Future<void> openMenu() async {
    if (menuOpen.value) return;
    _wasVisible = await windowManager.isVisible();
    _wasMax = await windowManager.isMaximized();
    _bounds = await windowManager.getBounds();
    final dpr = PlatformDispatcher.instance.displays.first.devicePixelRatio;
    final work = workArea();
    final wa = Rect.fromLTRB(work.left / dpr, work.top / dpr, work.right / dpr, work.bottom / dpr);
    // Centrado sobre el icono de la bandeja (o el puntero) y pegado a la barra de tareas, sin salirse.
    Offset anchor = _cursor() / dpr;
    try {
      final ic = await trayManager.getBounds();
      if (ic != null && ic.width > 0) anchor = Offset(ic.center.dx / dpr, ic.top / dpr);
    } catch (_) {}
    final m = menuSize;
    final x = (anchor.dx - m.width / 2).clamp(wa.left + 6, wa.right - m.width - 6);
    final y = anchor.dy < wa.bottom ? (anchor.dy - m.height - 8).clamp(wa.top + 6, wa.bottom - m.height - 6) : wa.bottom - m.height - 8;
    menuOpen.value = true;
    _openedAt = DateTime.now();
    if (_wasMax) await windowManager.unmaximize();
    await windowManager.setMinimumSize(const Size(160, 120));
    await windowManager.setSkipTaskbar(true);
    await windowManager.setAlwaysOnTop(true);
    final box = Rect.fromLTWH(x.toDouble(), y.toDouble(), m.width, m.height);
    await windowManager.setBounds(box);
    await windowManager.show();
    // Una ventana oculta que estaba maximizada (arranque en pantallas pequeñas) ignora el tamaño puesto antes de
    // enseñarla: se quita el maximizado y se vuelve a fijar el tamaño del menú ya visible.
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    if ((await windowManager.getBounds()).size != box.size) await windowManager.setBounds(box);
    Future<void>.delayed(const Duration(milliseconds: 60), () => menuOpen.value ? roundWindow(18) : null);
    await windowManager.focus();
    // Cierre fiable: clic fuera del menú (botón izquierdo o derecho) o tecla Esc.
    final r = Rect.fromLTWH(x * dpr, y * dpr, m.width * dpr, m.height * dpr);
    _watch?.cancel();
    _watch = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (!menuOpen.value || DateTime.now().difference(_openedAt).inMilliseconds < 350) return;
      final down = (_keyState(0x01) & 0x8000) != 0 || (_keyState(0x02) & 0x8000) != 0;
      final esc = (_keyState(0x1B) & 0x8000) != 0;
      if (esc || (down && !r.inflate(2).contains(_cursor()))) closeMenu();
    });
  }

  Future<void> closeMenu({bool showApp = false}) async {
    if (!menuOpen.value) {
      if (showApp) await _show(); // menú nativo (Linux/macOS): no hay ventana-menú que deshacer
      return;
    }
    _watch?.cancel();
    await windowManager.hide();
    roundWindow(0);
    menuOpen.value = false;
    await windowManager.setAlwaysOnTop(false);
    // El botón de la barra de tareas solo vuelve si se enseña la ventana (ver _show): si se quitara aquí el
    // «saltar barra», Windows dejaría en la barra la ventanita del menú oculta, en negro.
    // Si estaba en modo mini, vuelve a su ventanita (pequeña y siempre encima).
    final mini = MiniMode.instance.active.value;
    await windowManager.setMinimumSize(mini ? const Size(240, 70) : Guard.instance.locked ? const Size(400, 300) : winMin);
    if (mini) {
      await windowManager.setAlwaysOnTop(true);
      Future<void>.delayed(const Duration(milliseconds: 250), () => MiniMode.instance.active.value && !menuOpen.value ? roundWindow(20) : null);
    }
    final b = _bounds;
    if (b != null) await windowManager.setBounds(b);
    if (_wasMax) await windowManager.maximize();
    if (showApp || _wasVisible) await _show();
  }

  /// Si la ventana se enseña desde fuera (otra copia de Kairo o Ctrl+Alt+K), recupera su botón de la barra de tareas.
  @override
  void onWindowFocus() {
    if (!menuOpen.value) unawaited(windowManager.setSkipTaskbar(false));
  }

  /// Al hacer clic fuera del menú, se cierra (como un menú normal).
  @override
  void onWindowBlur() {
    if (menuOpen.value && DateTime.now().difference(_openedAt).inMilliseconds > 400) closeMenu();
  }

  Future<void> action(String key) async {
    switch (key) {
      case 'open':
        await MiniMode.instance.exit();
        await closeMenu(showApp: true);
      case 'mini':
        await closeMenu(showApp: true);
        await MiniMode.instance.enter();
      case 'screen':
        await _h?.setScreen(!act.Actions.screenEnabled.value);
        await closeMenu();
      case 'panic':
        await _h?.panic();
        await closeMenu();
      case 'lock':
        await closeMenu(showApp: true);
        Guard.instance.lock();
      case 'quit':
        await quit();
    }
  }

  /// Cerrar la ventana la oculta en la bandeja (Kairo sigue atendiendo al móvil).
  @override
  Future<void> onWindowClose() async {
    if (menuOpen.value) return closeMenu();
    if (await windowManager.isPreventClose()) {
      await windowManager.hide();
      hiddenOnce.value = true;
    }
  }

  Future<void> quit() async {
    await _h?.stop();
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    exit(0);
  }
}

/// El menú de la bandeja con el diseño de Kairo.
class TrayMenuView extends StatefulWidget {
  const TrayMenuView({super.key});
  @override
  State<TrayMenuView> createState() => _TrayMenuViewState();
}

class _TrayMenuViewState extends State<TrayMenuView> {
  static const sel = 0; // «Abrir Kairo», la principal

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final t = KTray.instance;
    return Material(
      type: MaterialType.transparency,
      child: KBg(
        small: true,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: ValueListenableBuilder<bool>(
            valueListenable: act.Actions.screenEnabled,
            builder: (_, screen, __) {
              final items = <(KIconData, String, String, String)?>[
                (KI.desktop, 'Abrir Kairo', '', 'open'),
                (KI.frame, 'Modo mini', '', 'mini'),
                (KI.mouse, 'Control de pantalla', screen ? 'Activo' : 'Apagado', 'screen'),
                null,
                if (Guard.instance.hasPin) (KI.lock, 'Bloquear Kairo', '', 'lock'),
                (KI.halt, 'Detener todo', '', 'panic'),
                null,
                (KI.power, 'Salir', '', 'quit'),
              ];
              return Column(children: [
                for (final (i, x) in items.indexed)
                  if (x == null)
                    Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), color: k.line)
                  else
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => t.action(x.$4),
                        child: Container(
                          height: 37,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), gradient: sel == i ? down(k.met) : null),
                          child: Row(children: [
                            KIcon(x.$1, size: 17, color: sel == i ? k.onMet : k.fg),
                            const SizedBox(width: 12),
                            Expanded(child: Text(tr(x.$2), maxLines: 1, style: ts(14, c: sel == i ? k.onMet : k.fg))),
                            Text(tr(x.$3), style: ts(13, c: sel == i ? k.onMet : k.mute)),
                          ]),
                        ),
                      ),
                    ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}
