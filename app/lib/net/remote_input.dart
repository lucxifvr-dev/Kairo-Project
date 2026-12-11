import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// Ratón y teclado del PC controlados desde el móvil (touchpad virtual), y vista de la pantalla.
/// Solo funciona si el usuario lo activó en la PC (ajuste remoteInput). Cada uso enciende
/// un aviso visible en el escritorio ([active]).
class RemoteInput {
  RemoteInput._();
  static final instance = RemoteInput._();

  /// Última vez que se usó (para el aviso «Control remoto activo» en la PC).
  final active = ValueNotifier<DateTime?>(null);

  late final _u = DynamicLibrary.open('user32.dll');
  late final _getCursor = _u.lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>('GetCursorPos');
  late final _setCursor = _u.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('SetCursorPos');
  late final _mouse = _u.lookupFunction<Void Function(Uint32, Uint32, Uint32, Int32, IntPtr), void Function(int, int, int, int, int)>('mouse_event');
  late final _key = _u.lookupFunction<Void Function(Uint8, Uint8, Uint32, IntPtr), void Function(int, int, int, int)>('keybd_event');

  static const _leftDown = 0x02, _leftUp = 0x04, _rightDown = 0x08, _rightUp = 0x10, _wheel = 0x0800, _keyUp = 0x02;

  /// Teclas permitidas (nombre → código virtual). Nada de Win+R, Alt+F4 ni combinaciones peligrosas.
  static const keys = {
    'enter': 0x0D, 'escape': 0x1B, 'backspace': 0x08, 'tab': 0x09, 'space': 0x20, 'delete': 0x2E,
    'left': 0x25, 'up': 0x26, 'right': 0x27, 'down': 0x28, 'home': 0x24, 'end': 0x23, 'pageup': 0x21, 'pagedown': 0x22,
    'f5': 0x74, 'b': 0x42, 'volup': 0xAF, 'voldown': 0xAE, 'mute': 0xAD, 'playpause': 0xB3, 'next': 0xB0, 'prev': 0xB1,
  };

  void _touch() => active.value = DateTime.now();

  void move(int dx, int dy) {
    _touch();
    final p = calloc<Int32>(2);
    try {
      _getCursor(p);
      _setCursor(p[0] + dx.clamp(-400, 400), p[1] + dy.clamp(-400, 400));
    } finally {
      calloc.free(p);
    }
  }

  void click({bool right = false, bool double = false}) {
    _touch();
    for (var i = 0; i < (double ? 2 : 1); i++) {
      _mouse(right ? _rightDown : _leftDown, 0, 0, 0, 0);
      _mouse(right ? _rightUp : _leftUp, 0, 0, 0, 0);
    }
  }

  void scroll(int dy) {
    _touch();
    _mouse(_wheel, 0, 0, (-dy).clamp(-1200, 1200), 0);
  }

  bool key(String name) {
    final vk = keys[name];
    if (vk == null) return false;
    _touch();
    _key(vk, 0, 0, 0);
    _key(vk, 0, _keyUp, 0);
    return true;
  }

  /// Escribe texto en la ventana activa (máx. 500 caracteres). Nunca en campos de contraseña ni terminales:
  /// esa comprobación la hace la herramienta de pantalla; aquí se limita la longitud y se escapan los caracteres especiales.
  Future<void> type(String text) async {
    if (text.isEmpty || text.length > 500) return;
    _touch();
    final esc = text.replaceAllMapped(RegExp(r'[+^%~(){}\[\]]'), (m) => '{${m[0]}}').replaceAll('\n', '{ENTER}');
    final script = "Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.SendKeys]::SendWait('${esc.replaceAll("'", "''")}')";
    final bytes = <int>[];
    for (final u in script.codeUnits) {
      bytes
        ..add(u & 255)
        ..add(u >> 8);
    }
    await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-EncodedCommand', base64Encode(bytes)]);
  }

  /// Captura de TODA la pantalla en JPEG (base64), reducida a [width] px. Solo bajo petición expresa del usuario.
  Future<String?> screen({int width = 960, int quality = 55}) async {
    _touch();
    final script = '''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public class KDpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[void][KDpi]::SetProcessDPIAware()
\$b = [System.Windows.Forms.SystemInformation]::VirtualScreen
\$bmp = New-Object System.Drawing.Bitmap \$b.Width, \$b.Height
\$g = [System.Drawing.Graphics]::FromImage(\$bmp); \$g.CopyFromScreen(\$b.Left, \$b.Top, 0, 0, \$bmp.Size)
\$w = [Math]::Min($width, \$b.Width); \$h = [int](\$b.Height * \$w / \$b.Width)
\$s = New-Object System.Drawing.Bitmap \$w, \$h; \$g2 = [System.Drawing.Graphics]::FromImage(\$s)
\$g2.InterpolationMode = 'HighQualityBicubic'; \$g2.DrawImage(\$bmp, 0, 0, \$w, \$h)
\$enc = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { \$_.MimeType -eq 'image/jpeg' }
\$p = New-Object System.Drawing.Imaging.EncoderParameters 1
\$p.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, [long]$quality)
\$m = New-Object IO.MemoryStream; \$s.Save(\$m, \$enc, \$p); [Convert]::ToBase64String(\$m.ToArray())
''';
    final bytes = <int>[];
    for (final u in script.codeUnits) {
      bytes
        ..add(u & 255)
        ..add(u >> 8);
    }
    final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-EncodedCommand', base64Encode(bytes)]);
    final out = '${r.stdout}'.trim();
    return r.exitCode == 0 && out.length > 100 ? out : null;
  }
}
