import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:window_manager/legacy.dart' show windowManager;

/// ¿Se está viendo Kairo? En la bandeja, minimizado o con el móvil en otra app no hace falta consultar ni dibujar nada:
/// las pantallas se ponen al día al volver. (El anfitrión sigue atendiendo al móvil igual.)
class Vis {
  Vis._();
  static final on = ValueNotifier<bool>(true);
  static Timer? _trim;
  // ignore: unused_field
  static AppLifecycleListener? _l;

  static bool get _desk => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// [hidden]: Kairo arrancó directo a la bandeja.
  static void start({bool hidden = false}) {
    if (hidden) _set(false);
    _l ??= AppLifecycleListener(onStateChange: (s) {
      // En la PC manda el estado real de la ventana; el aviso del sistema solo sirve para mirarlo antes.
      if (_desk) {
        unawaited(check());
      } else {
        _set(s == AppLifecycleState.resumed || s == AppLifecycleState.inactive);
      }
    });
  }

  /// Mira si la ventana está de verdad a la vista. Se llama cada pocos segundos: no depende de que llegue un aviso.
  static Future<void> check() async {
    if (!_desk) return;
    try {
      _set(await windowManager.isVisible() && !await windowManager.isMinimized());
    } catch (_) {}
  }

  static void _set(bool v) {
    if (v == on.value) return;
    on.value = v;
    _trim?.cancel();
    if (v) return;
    // Un rato sin verse: se sueltan las imágenes y Windows recupera la memoria que no se está usando.
    _trim = Timer(const Duration(seconds: 20), () {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      if (!Platform.isWindows) return;
      try {
        final k = DynamicLibrary.open('kernel32.dll');
        final me = k.lookupFunction<IntPtr Function(), int Function()>('GetCurrentProcess')();
        k.lookupFunction<Int32 Function(IntPtr, IntPtr, IntPtr), int Function(int, int, int)>('SetProcessWorkingSetSize')(me, -1, -1);
      } catch (_) {}
    });
  }
}
