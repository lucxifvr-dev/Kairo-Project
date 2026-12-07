import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/stores.dart';

void main() {
  group('ocultar datos sensibles', () {
    test('correos, teléfonos, tarjetas e IBAN', () {
      final r = redactSensitive('Escribe a ana.perez@gmail.com o llama al +34 612 345 678. '
          'Tarjeta 4111 1111 1111 1111 e IBAN ES91 2100 0418 4502 0005 1332.');
      expect(r.contains('ana.perez'), isFalse);
      expect(r.contains('612 345'), isFalse);
      expect(r.contains('4111'), isFalse);
      expect(r.contains('ES91'), isFalse);
      expect(r, contains('[correo oculto]'));
      expect(r, contains('[teléfono oculto]'));
    });
    test('no toca horas, porcentajes ni rutas', () {
      const t = 'Pon el volumen al 40 % a las 18:30 y abre C:\\Users\\Docs\\2024 informe v1.2';
      expect(redactSensitive(t), t);
    });
  });

  group('ajustes del anfitrión', () {
    test('rechaza claves desconocidas o de tipo incorrecto', () async {
      final s = HostSettings.instance;
      expect(await s.set('no_existe', true), isFalse);
      expect(await s.set('redact', 'sí'), isFalse);
      expect(await s.set('autoDeleteDays', 'x'), isFalse);
      expect(s.get<bool>('redact'), isTrue);
    });
  });
}
