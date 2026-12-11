import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import '../net/stores.dart' show kairoDir;

/// Atajo global para abrir Kairo (Windows). Se guarda en %APPDATA%\Kairo\hotkey.txt y el ejecutable
/// lo vuelve a registrar al momento (mensaje WM_APP+7), sin reiniciar.
class Hotkey {
  static const options = <(String, String)>[
    ('ctrl+alt+k', 'Ctrl + Alt + K'),
    ('ctrl+shift+k', 'Ctrl + Mayús + K'),
    ('ctrl+alt+space', 'Ctrl + Alt + Espacio'),
    ('win+alt+k', 'Win + Alt + K'),
    ('f9', 'F9'),
    ('off', 'Desactivado'),
  ];

  static File get _f => File('$kairoDir${Platform.pathSeparator}hotkey.txt');

  static String current() {
    try {
      final v = _f.readAsStringSync().trim().toLowerCase();
      return options.any((o) => o.$1 == v) ? v : 'ctrl+alt+k';
    } catch (_) {
      return 'ctrl+alt+k';
    }
  }

  static Future<void> set(String v) async {
    await _f.parent.create(recursive: true);
    await _f.writeAsString(v);
    if (!Platform.isWindows) return;
    final u = DynamicLibrary.open('user32.dll');
    final find = u.lookupFunction<IntPtr Function(Pointer<Utf16>, Pointer<Utf16>), int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
    final post = u.lookupFunction<Int32 Function(IntPtr, Uint32, IntPtr, IntPtr), int Function(int, int, int, int)>('PostMessageW');
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(), title = 'Kairo'.toNativeUtf16();
    try {
      final h = find(cls, title);
      if (h != 0) post(h, 0x8000 + 7 /* WM_APP+7 */, 0, 0);
    } finally {
      calloc.free(cls);
      calloc.free(title);
    }
  }
}
