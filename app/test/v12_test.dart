import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/actions/actions.dart';
import 'package:kairo/net/bridge.dart';

void main() {
  group('Wake-on-LAN', () {
    test('el paquete mágico tiene el formato estándar', () {
      final mac = parseMac('02:00:5E:10:20:30')!;
      final p = magicPacket(mac);
      expect(p.length, 102);
      expect(p.sublist(0, 6), List.filled(6, 255));
      for (var i = 0; i < 16; i++) {
        expect(p.sublist(6 + i * 6, 12 + i * 6), mac);
      }
    });

    test('el paquete sale por la red local y llega por difusión', () async {
      // Escucha en el puerto 9 de esta misma PC: la difusión local vuelve al propio equipo.
      RawDatagramSocket rx;
      try {
        rx = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 9, reuseAddress: true);
      } catch (_) {
        markTestSkipped('puerto 9 ocupado');
        return;
      }
      final got = Completer<List<int>>();
      rx.listen((e) {
        final d = rx.receive();
        if (d != null && d.data.length == 102 && !got.isCompleted) got.complete(d.data);
      });
      final mac = [0x02, 0x11, 0x22, 0x33, 0x44, 0x55];
      final n = await sendMagicPacket(mac);
      expect(n, greaterThan(0));
      final data = await got.future.timeout(const Duration(seconds: 3), onTimeout: () => const []);
      rx.close();
      if (data.isEmpty) {
        markTestSkipped('esta red no devuelve la difusión al propio equipo');
        return;
      }
      expect(data, magicPacket(mac));
    });
  });

  group('acciones 1.2', () {
    test('la limpieza pide confirmación y la vista previa no', () {
      expect(Actions.riskOf('clean_pc'), Risk.confirm);
      expect(Actions.riskOf('clean_pc_preview'), Risk.free);
    });

    test('la limpieza se ofrece a la IA solo en Windows', () {
      final names = Actions.declarations.map((d) => d['name']).toSet();
      expect(names.contains('clean_pc'), Platform.isWindows);
      expect(names.contains('get_time'), isTrue);
    });

    test('las rutas siguen limitadas a Documentos, Descargas y Escritorio', () {
      expect(Actions.resolvePath('documents/nota.txt'), isNotNull);
      expect(Actions.resolvePath('documents/../../secreto.txt'), isNull);
      expect(Actions.resolvePath(Platform.isWindows ? r'C:\Windows\win.ini' : '/etc/passwd'), isNull);
    });
  });
}
