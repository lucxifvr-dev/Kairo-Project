import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/pairing.dart';
import 'package:kairo/net/protocol.dart';

void main() {
  group('protocolo', () {
    test('rechaza mensajes mal formados o de otra versión', () {
      expect(Envelope.decode('no json'), isNull);
      expect(Envelope.decode(42), isNull);
      expect(Envelope.decode('{"v":99,"id":"a","type":"x"}'), isNull);
      expect(Envelope.decode('{"v":1,"type":"x"}'), isNull);
      expect(Envelope.decode('{"v":1,"id":1,"type":"x"}'), isNull);
    });
    test('ida y vuelta conserva los campos', () {
      final e = Envelope('chat_send', payload: {'chatId': 'abc123', 'text': 'hola'});
      final d = Envelope.decode(e.encode())!;
      expect(d.id, e.id);
      expect(d.payload['text'], 'hola');
    });
    test('los ids son aleatorios', () {
      final ids = {for (var i = 0; i < 500; i++) Envelope('x').id};
      expect(ids.length, 500);
    });
  });
  group('secretos', () {
    test('comparación en tiempo constante distingue longitudes y contenido', () {
      expect(constEq('abc', 'abc'), isTrue);
      expect(constEq('abc', 'abd'), isFalse);
      expect(constEq('abc', 'abcd'), isFalse);
    });
    test('el hash del token no revela el token', () {
      final t = b64url(randomBytes(32));
      expect(sha256Hex(t).contains(t), isFalse);
      expect(sha256Hex(t).length, 64);
    });
  });
}
