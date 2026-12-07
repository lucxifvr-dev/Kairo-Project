import 'dart:io';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart' show windowManager, WindowListener;
import '../actions/actions.dart' as act;
import '../net/host.dart';
import 'guard.dart';

/// Icono en la bandeja del sistema (junto al reloj). Cerrar la ventana deja Kairo en segundo plano:
/// el móvil necesita que el anfitrión siga funcionando.
class KTray with TrayListener, WindowListener {
  KTray._();
  static final instance = KTray._();
  HostServer? _h;
  bool _ready = false;
  final hiddenOnce = ValueNotifier<bool>(false);

  Future<void> init(HostServer h) async {
    if (_ready || !Platform.isWindows) return;
    _ready = true;
    _h = h;
    try {
      await trayManager.setIcon('assets/tray.ico');
      await trayManager.setToolTip('Kairo · anfitrión activo');
      await _menu();
      trayManager.addListener(this);
      act.Actions.screenEnabled.addListener(_menu);
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> _menu() async {
    final on = act.Actions.screenEnabled.value;
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'open', label: 'Abrir Kairo'),
      MenuItem.separator(),
      MenuItem(key: 'screen', label: on ? 'Desactivar control de pantalla' : 'Activar control de pantalla'),
      MenuItem(key: 'panic', label: 'Detener todo ahora'),
      if (Guard.instance.hasPin) MenuItem(key: 'lock', label: 'Bloquear Kairo'),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: 'Salir de Kairo (el móvil dejará de funcionar)'),
    ]));
  }

  Future<void> _show() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void onTrayIconMouseDown() => _show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  Future<void> onTrayMenuItemClick(MenuItem item) async {
    switch (item.key) {
      case 'open':
        await _show();
      case 'screen':
        await _h?.setScreen(!act.Actions.screenEnabled.value);
      case 'panic':
        await _h?.panic();
      case 'lock':
        Guard.instance.lock();
        await _show();
      case 'quit':
        await quit();
    }
  }

  /// Cerrar la ventana la oculta en la bandeja (Kairo sigue atendiendo al móvil).
  @override
  Future<void> onWindowClose() async {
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
