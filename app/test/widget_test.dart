import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/bridge.dart';
import 'package:kairo/net/wake.dart';
import 'package:kairo/ui/chat.dart';
import 'package:kairo/ui/icons.dart';
import 'package:kairo/ui/kit.dart';

Widget _wrap(Widget w) => MaterialApp(theme: kairoTheme(Brightness.dark), home: Scaffold(body: w));

void main() {
  group('interfaz', () {
    testWidgets('el logo y los componentes se dibujan sin errores', (t) async {
      await t.pumpWidget(_wrap(const Column(children: [
        KLogo(40, tile: true),
        Btn('Permitir', kind: BtnKind.primary),
        Pill('PC conectada'),
        Empty(KI.chat, 'Vacío'),
      ])));
      expect(find.text('Permitir'), findsOneWidget);
      expect(find.text('PC conectada'), findsOneWidget);
    });

    testWidgets('el texto de la IA muestra código y negritas', (t) async {
      await t.pumpWidget(_wrap(const RichBody('Hola **mundo** y `x`\n```\ncodigo\n```', color: Colors.white)));
      expect(find.text('codigo'), findsOneWidget);
    });

    test('formato de hora corto', () {
      final now = DateTime.now();
      expect(hhmm(DateTime(now.year, now.month, now.day, 9, 5).millisecondsSinceEpoch), '09:05');
      expect(hhmm(null), '');
    });
  });

  group('puente (TV box)', () {
    const secret = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
    test('el código del puente se codifica y decodifica', () {
      final c = decodeBridgeCode(encodeBridgeCode('100.64.1.2', 8766, secret))!;
      expect(c.host, '100.64.1.2');
      expect(c.port, 8766);
      expect(c.secret, secret);
    });
    test('códigos de puente inválidos se rechazan', () {
      expect(decodeBridgeCode('krb-1.2.3.4-8766-corto'), isNull);
      expect(decodeBridgeCode('kro-AAAA'), isNull);
      expect(decodeBridgeCode('krb-999.2.3.4-8766-$secret'), isNull);
      expect(decodeBridgeCode('krb-1.2.3.4-70000-$secret'), isNull);
    });
    test('la firma depende de todos los campos', () {
      final a = bridgeSign(secret, 'AA:BB:CC:DD:EE:FF', 1000, 'n1');
      expect(bridgeSign(secret, 'aa:bb:cc:dd:ee:ff', 1000, 'n1'), a); // MAC sin distinguir mayúsculas
      expect(bridgeSign(secret, 'aa:bb:cc:dd:ee:00', 1000, 'n1'), isNot(a));
      expect(bridgeSign(secret, 'aa:bb:cc:dd:ee:ff', 1001, 'n1'), isNot(a));
      expect(bridgeSign(secret, 'aa:bb:cc:dd:ee:ff', 1000, 'n2'), isNot(a));
      expect(bridgeSign('f$secret'.substring(0, 64), 'aa:bb:cc:dd:ee:ff', 1000, 'n1'), isNot(a));
    });
    test('MAC válidas e inválidas', () {
      expect(parseMac('aa:bb:cc:dd:ee:ff'), [170, 187, 204, 221, 238, 255]);
      expect(parseMac('AA-BB-CC-DD-EE-FF'), isNotNull);
      expect(parseMac('aa:bb:cc'), isNull);
      expect(parseMac('zz:bb:cc:dd:ee:ff'), isNull);
      expect(parseMac(null), isNull);
    });
  });

  group('encendido por voz/texto', () {
    test('separa encender y la tarea', () {
      final r = parseWake('enciende la PC y luego abre Spotify');
      expect(r.wake, isTrue);
      expect(r.task, 'abre Spotify');
    });
    test('sin orden de encendido no hace nada', () {
      expect(parseWake('qué hora es').wake, isFalse);
    });
  });
}
