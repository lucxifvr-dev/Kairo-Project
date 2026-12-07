import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../prefs.dart';

/// Sonidos sutiles generados por Kairo (no hay archivos de audio de terceros).
/// En Windows suenan por el reproductor del sistema; en Android se usa vibración háptica.
class Sfx {
  Sfx._();
  static final _files = <String, String>{};

  /// Tonos: (frecuencias en Hz, duración ms por nota, volumen 0-1).
  static const _defs = {
    'send': ([880.0], 55, .16),
    'done': ([660.0, 990.0], 70, .15),
    'error': ([392.0, 294.0], 90, .16),
    'attention': ([740.0, 740.0], 80, .18),
  };

  static Uint8List _wav(List<double> freqs, int ms, double vol) {
    const rate = 22050;
    final n = rate * ms ~/ 1000;
    final total = n * freqs.length;
    final data = ByteData(44 + total * 2);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + total * 2, Endian.little);
    str(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, total * 2, Endian.little);
    var o = 44;
    for (final f in freqs) {
      for (var i = 0; i < n; i++) {
        // Envolvente suave (sin chasquidos): subida y caída en coseno.
        final env = math.sin(math.pi * i / n);
        final v = math.sin(2 * math.pi * f * i / rate) * env * vol;
        data.setInt16(o, (v * 32767).round(), Endian.little);
        o += 2;
      }
    }
    return data.buffer.asUint8List();
  }

  static Future<void> play(String name) async {
    if (!Prefs.instance.sounds) return;
    try {
      if (Platform.isAndroid) {
        await (name == 'error' || name == 'attention' ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact());
        return;
      }
      if (!Platform.isWindows) return;
      var path = _files[name];
      if (path == null) {
        final d = _defs[name];
        if (d == null) return;
        final f = File('${Directory.systemTemp.path}${Platform.pathSeparator}kairo_$name.wav');
        await f.writeAsBytes(_wav(d.$1, d.$2, d.$3));
        path = _files[name] = f.path;
      }
      await Process.start('powershell', ['-NoProfile', '-NonInteractive', '-Command', "(New-Object Media.SoundPlayer '$path').PlaySync()"],
          mode: ProcessStartMode.detached);
    } catch (_) {}
  }
}
