import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

/// Esquinas redondas para las ventanitas de Kairo (modo mini y menú de la bandeja). Windows 10 no las ofrece, así que se
/// recorta la ventana con una región. radius 0 = quitar el recorte (ventana normal).
void roundWindow(double radius) {
  if (!Platform.isWindows) return;
  final u = DynamicLibrary.open('user32.dll'), g = DynamicLibrary.open('gdi32.dll');
  final find = u.lookupFunction<IntPtr Function(Pointer<Utf16>, Pointer<Utf16>), int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
  final setRgn = u.lookupFunction<Int32 Function(IntPtr, IntPtr, Int32), int Function(int, int, int)>('SetWindowRgn');
  final client = u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetClientRect');
  final window = u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetWindowRect');
  final toScreen = u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('ClientToScreen');
  final dpiOf = u.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('GetDpiForWindow');
  final create = g.lookupFunction<IntPtr Function(Int32, Int32, Int32, Int32, Int32, Int32), int Function(int, int, int, int, int, int)>('CreateRoundRectRgn');
  final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(), title = 'Kairo'.toNativeUtf16();
  final r = calloc<Int32>(4), w = calloc<Int32>(4), p = calloc<Int32>(2);
  try {
    final h = find(cls, title);
    if (h == 0) return;
    if (radius <= 0) {
      setRgn(h, 0, 1);
      return;
    }
    client(h, r);
    window(h, w);
    toScreen(h, p);
    final x = p[0] - w[0], y = p[1] - w[1], d = (radius * 2 * dpiOf(h) / 96).round();
    // Windows se queda con la región: no hay que liberarla.
    setRgn(h, create(x, y, x + r[2] + 1, y + r[3] + 1, d, d), 1);
  } finally {
    for (final q in [cls, title, r, w, p]) {
      calloc.free(q);
    }
  }
}

/// Abre el dictado de Windows (Win + H) sobre la caja de texto que tiene el foco. Es gratis y viene con el sistema.
void windowsDictation() {
  if (!Platform.isWindows) return;
  final key = DynamicLibrary.open('user32.dll').lookupFunction<Void Function(Uint8, Uint8, Uint32, IntPtr), void Function(int, int, int, int)>('keybd_event');
  key(0x5B, 0, 0, 0);
  key(0x48, 0, 0, 0);
  key(0x48, 0, 2, 0);
  key(0x5B, 0, 2, 0);
}
