import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/budget.dart';
import 'package:kairo/net/pairing.dart';
import 'package:kairo/net/schedule.dart';
import 'package:kairo/net/wake.dart';

void main() {
  group('vinculación', () {
    test('el token se codifica y decodifica sin pérdidas', () {
      final t = encodeToken(InternetAddress('100.64.1.2'), 8765, List.filled(10, 7));
      final i = decodeToken(t)!;
      expect(i.host, '100.64.1.2');
      expect(i.port, 8765);
      expect(i.secret, '07070707070707070707');
    });
    test('los tokens inválidos se rechazan', () {
      expect(decodeToken('hola'), isNull);
      expect(decodeToken('kro-AAAA'), isNull);
    });
    test('constEq compara textos completos', () {
      expect(constEq('abc', 'abc'), isTrue);
      expect(constEq('abc', 'abd'), isFalse);
      expect(constEq('a', 'ab'), isFalse);
    });
  });

  group('presupuesto de tokens', () {
    test('avisa al 80 % y al 100 % una sola vez', () async {
      final b = TokenBudget();
      await b.set(1000, false);
      expect(b.add(700), isNull);
      expect(b.add(150), contains('80'));
      expect(b.exceeded, isFalse);
      expect(b.add(200), contains('agotado'));
      expect(b.exceeded, isTrue);
      expect(b.add(10), isNull);
    });
    test('con bloqueo, el aviso final lo indica', () async {
      final b = TokenBudget();
      await b.set(100, true);
      expect(b.add(150), contains('pausa'));
    });
    test('sin límite nunca avisa', () async {
      final b = TokenBudget();
      expect(b.add(1000000), isNull);
      expect(b.exceeded, isFalse);
    });
  });

  group('tareas programadas', () {
    final lunes = DateTime(2026, 11, 16, 9, 5);

    test('se ejecuta solo en su ventana de 15 minutos y una vez al día', () async {
      final st = ScheduleStore();
      await st.add('abrir Spotify', '09:00', 'daily');
      final id = '${st.tasks.value.first['id']}';
      expect(st.due(lunes), hasLength(1));
      expect(st.due(DateTime(2026, 11, 16, 8, 59)), isEmpty);
      expect(st.due(DateTime(2026, 11, 16, 9, 20)), isEmpty);
      await st.markRun(id, now: lunes);
      expect(st.due(lunes), isEmpty);
      expect(st.due(DateTime(2026, 11, 17, 9, 5)), hasLength(1));
    });
    test('lunes a viernes no se ejecuta en sábado', () async {
      final st = ScheduleStore();
      await st.add('x', '09:00', 'weekdays');
      expect(st.due(DateTime(2026, 11, 14, 9, 5)), isEmpty);
      expect(st.due(lunes), hasLength(1));
    });
    test('una vez se desactiva tras ejecutarse', () async {
      final st = ScheduleStore();
      await st.add('x', '09:00', 'once');
      await st.markRun('${st.tasks.value.first['id']}', now: lunes);
      expect(st.tasks.value.first['enabled'], isFalse);
    });
    test('rechaza tareas no válidas', () async {
      final st = ScheduleStore();
      expect(st.add('', '09:00', 'daily'), throwsArgumentError);
      expect(st.add('x', '25:00', 'daily'), throwsArgumentError);
      expect(st.add('x', '09:00', 'weekly'), throwsArgumentError);
    });
  });

  group('encender la PC desde el chat', () {
    test('separa encender y tarea posterior', () {
      final r = parseWake('enciende la PC y luego abre Spotify');
      expect(r.wake, isTrue);
      expect(r.task, 'abre Spotify');
    });
    test('sin orden de encender, todo es tarea', () {
      final r = parseWake('abre Spotify');
      expect(r.wake, isFalse);
      expect(r.task, 'abre Spotify');
    });
    test('solo encender', () {
      final r = parseWake('enciéndeme la compu');
      expect(r.wake, isTrue);
      expect(r.task, isEmpty);
    });
  });
}
