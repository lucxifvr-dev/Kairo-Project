part of 'host.dart';

// ───────────── Funciones con el móvil (1.2, tanda 3) ─────────────
//  · mando de presentaciones (flechas, F5, Esc, pantalla negra) sin activar el control remoto completo,
//  · «busca mi móvil»: la PC hace sonar el móvil,
//  · batería del móvil visible en la PC,
//  · fotos del móvil → PDF en la PC (escanear documentos) y abrir en la PC lo recibido.

/// Estado que cada móvil manda (batería), por nombre de dispositivo.
final phoneStatus = <String, Map<String, Object?>>{};

const _slideKeys = {'next': 'right', 'prev': 'left', 'start': 'f5', 'end': 'escape', 'black': 'b'};

extension _Phone on HostServer {
  Future<Map<String, Object?>> _phoneMsg(WebSocket ws, String type, Map<String, Object?> p) async {
    switch (type) {
      case 'slide':
        // Solo estas teclas: es un mando de diapositivas, no un teclado.
        if (!Platform.isWindows) throw StateError('windows_only');
        final k = _slideKeys['${p['key']}'];
        if (k == null || !RemoteInput.instance.key(k)) throw StateError('bad_key');
        return {'ok': true};
      case 'phone_status':
        final name = _auth[ws]?.name ?? '';
        if (name.isEmpty) throw StateError('bad');
        phoneStatus[name] = {
          'battery': (p['battery'] as num?)?.toInt(),
          'charging': p['charging'] == true,
          'ts': DateTime.now().millisecondsSinceEpoch,
        };
        final b = (p['battery'] as num?)?.toInt();
        // Aviso en la PC si el móvil se queda sin batería (una vez por bajada).
        if (b != null && b <= 15 && p['charging'] != true && _lowPhone.add(name)) _noticePC('📱 $name al $b % de batería');
        if (b != null && b > 20) _lowPhone.remove(name);
        return {'ok': true};
      case 'find_phone':
        if (!_isLocal(ws)) throw StateError('local_only');
        return {'rang': _ringPhones()};
      case 'images_to_pdf':
        return await _imagesToPdf(p);
      case 'open_received':
        // Abre en la PC un archivo recién recibido del móvil (solo dentro de Descargas/Kairo).
        final s = Platform.pathSeparator;
        final dir = '$userHome${s}Downloads${s}Kairo$s';
        final path = '${p['path'] ?? ''}';
        if (!path.startsWith(dir) || path.contains('..') || !File(path).existsSync()) throw StateError('bad');
        // Solo documentos, imágenes, audio y vídeo: cualquier otra cosa (programas, scripts, accesos…) no se abre.
        if (!RegExp(r'\.(pdf|txt|md|csv|docx|xlsx|pptx|odt|ods|odp|rtf|jpe?g|png|gif|webp|bmp|heic|mp3|m4a|wav|ogg|flac|opus|mp4|mkv|mov|webm|avi)$', caseSensitive: false).hasMatch(path)) {
          throw StateError('not_allowed');
        }
        if (Platform.isWindows) await Process.run('explorer.exe', [path]);
        return {'ok': true};
    }
    throw StateError('bad');
  }

  /// Envía «suena» a todos los móviles conectados. Devuelve cuántos lo recibieron.
  int _ringPhones() {
    var n = 0;
    for (final s in _auth.keys.toList()) {
      if (_isLocal(s)) continue;
      _send(s, Envelope('ring'));
      n++;
    }
    return n;
  }

  /// Junta en un PDF las fotos que el móvil acaba de subir (Descargas/Kairo) y borra las fotos.
  Future<Map<String, Object?>> _imagesToPdf(Map<String, Object?> p) async {
    final s = Platform.pathSeparator;
    final dir = '$userHome${s}Downloads${s}Kairo';
    final paths = [for (final x in (p['paths'] as List? ?? const [])) '$x'];
    if (paths.isEmpty || paths.length > 40) throw StateError('bad');
    final imgs = <Uint8List>[];
    for (final x in paths) {
      if (!x.startsWith('$dir$s') || x.contains('..') || !RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(x)) throw StateError('bad');
      imgs.add(await File(x).readAsBytes());
    }
    final pdf = jpegsToPdf(imgs);
    final n = DateTime.now();
    var dest = '$dir${s}Escaneo ${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')} ${n.hour.toString().padLeft(2, '0')}.${n.minute.toString().padLeft(2, '0')}.pdf';
    for (var i = 2; File(dest).existsSync(); i++) {
      dest = dest.replaceAll(RegExp(r'( \(\d+\))?\.pdf$'), ' ($i).pdf');
    }
    await File(dest).writeAsBytes(pdf);
    for (final x in paths) {
      try {
        await File(x).delete();
      } catch (_) {}
    }
    _notice('📄 Documento escaneado guardado en la PC: ${dest.split(s).last} (${imgs.length} página${imgs.length == 1 ? '' : 's'})');
    return {'path': dest, 'pages': imgs.length};
  }
}

final _lowPhone = <String>{};

/// Tamaño (ancho, alto) de un JPEG leyendo su cabecera SOF. null si no es un JPEG válido.
(int, int)? jpegSize(Uint8List b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) return null;
    final m = b[i + 1];
    final len = (b[i + 2] << 8) | b[i + 3];
    if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
      return ((b[i + 7] << 8) | b[i + 8], (b[i + 5] << 8) | b[i + 6]);
    }
    i += 2 + len;
  }
  return null;
}

/// PDF mínimo con una página por foto (cada JPEG va tal cual, sin recomprimir). Páginas A4 con la foto ajustada.
Uint8List jpegsToPdf(List<Uint8List> jpegs) {
  final out = BytesBuilder();
  final offs = <int>[];
  void w(String s) => out.add(latin1.encode(s));
  void obj(int n, void Function() body) {
    offs.add(out.length);
    w('$n 0 obj\n');
    body();
    w('\nendobj\n');
  }

  w('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
  final pages = jpegs.length;
  // 1 catálogo, 2 árbol de páginas, luego por página: página, contenido, imagen.
  obj(1, () => w('<< /Type /Catalog /Pages 2 0 R >>'));
  obj(2, () => w('<< /Type /Pages /Count $pages /Kids [${[for (var i = 0; i < pages; i++) '${3 + i * 3} 0 R'].join(' ')}] >>'));
  for (var i = 0; i < pages; i++) {
    final img = jpegs[i];
    final (iw, ih) = jpegSize(img) ?? (1000, 1414);
    const pw = 595.0, ph = 842.0, margin = 18.0;
    final sc = [(pw - 2 * margin) / iw, (ph - 2 * margin) / ih].reduce((a, b) => a < b ? a : b);
    final dw = iw * sc, dh = ih * sc, dx = (pw - dw) / 2, dy = (ph - dh) / 2;
    final p = 3 + i * 3, c = p + 1, im = p + 2;
    final content = 'q ${dw.toStringAsFixed(2)} 0 0 ${dh.toStringAsFixed(2)} ${dx.toStringAsFixed(2)} ${dy.toStringAsFixed(2)} cm /Im$i Do Q';
    obj(p, () => w('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pw $ph] /Resources << /XObject << /Im$i $im 0 R >> >> /Contents $c 0 R >>'));
    obj(c, () => w('<< /Length ${content.length} >>\nstream\n$content\nendstream'));
    obj(im, () {
      w('<< /Type /XObject /Subtype /Image /Width $iw /Height $ih /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${img.length} >>\nstream\n');
      out.add(img);
      w('\nendstream');
    });
  }
  final xref = out.length;
  w('xref\n0 ${offs.length + 1}\n0000000000 65535 f \n');
  for (final o in offs) {
    w('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  w('trailer\n<< /Size ${offs.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.toBytes();
}
