import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/host.dart';

/// Cabecera JPEG mínima: SOI + APP0 corto + SOF0 de 32×16.
Uint8List _fakeJpeg() => Uint8List.fromList([
      0xFF, 0xD8, // SOI
      0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, // APP0 (longitud 4)
      0xFF, 0xC0, 0x00, 0x11, 0x08, 0x00, 0x10, 0x00, 0x20, 0x03, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // SOF0
      0xFF, 0xD9,
    ]);

void main() {
  test('tamaño de un JPEG desde su cabecera', () {
    expect(jpegSize(_fakeJpeg()), (32, 16));
    expect(jpegSize(Uint8List.fromList([1, 2, 3, 4])), isNull);
  });
  test('PDF con una página por foto y tabla xref correcta', () {
    final pdf = jpegsToPdf([_fakeJpeg(), _fakeJpeg(), _fakeJpeg()]);
    final t = latin1.decode(pdf);
    expect(t.startsWith('%PDF-1.4'), isTrue);
    expect(t.contains('/Count 3'), isTrue);
    expect(t.trimRight().endsWith('%%EOF'), isTrue);
    // startxref apunta de verdad a la tabla xref.
    final x = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(t)![1]!);
    expect(t.substring(x, x + 4), 'xref');
  });
}
