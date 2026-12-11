import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/safe_http.dart';
import 'package:kairo/net/stores.dart';

void main() {
  // flutter_test sustituye el cliente web por uno falso: aquí hace falta el de verdad.
  setUp(() => HttpOverrides.global = null);

  test('direcciones privadas, también escondidas en IPv6', () {
    for (final a in ['127.0.0.1', '10.1.2.3', '172.16.0.1', '192.168.1.1', '100.100.1.1', '169.254.169.254', '0.0.0.0', '224.0.0.1', '::1', '::', 'fe80::1', 'fd00::1', '::ffff:192.168.1.1', '64:ff9b::10.0.0.1']) {
      expect(privateAddress(InternetAddress(a)), isTrue, reason: a);
    }
    for (final a in ['8.8.8.8', '172.32.0.1', '100.128.0.1', '2606:4700::1111']) {
      expect(privateAddress(InternetAddress(a)), isFalse, reason: a);
    }
  });

  test('el cliente web no llega a esta PC ni con nombres que la esconden', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var hits = 0;
    srv.listen((r) {
      hits++;
      r.response.close();
    });
    final c = publicHttp();
    for (final h in ['127.0.0.1', 'localhost', '2130706433', '127.1']) {
      await expectLater(() async => (await c.getUrl(Uri.parse('http://$h:${srv.port}/'))).close(), throwsA(anything), reason: h);
    }
    expect(hits, 0);
    c.close(force: true);
    await srv.close(force: true);
  });

  test('la dirección de actualizaciones no es un ajuste', () async {
    expect(HostSettings.defaults.containsKey('updateUrl'), isFalse);
    expect(await HostSettings.instance.set('updateUrl', 'https://malo.example/x'), isFalse);
  });

  test('marca «vino de internet»', () async {
    if (!Platform.isWindows) return;
    final d = await Directory.systemTemp.createTemp('k');
    final f = File('${d.path}\\a.txt')..writeAsStringSync('x');
    await markFromWeb(f.path);
    expect(utf8.decode(await File('${f.path}:Zone.Identifier').readAsBytes()), contains('ZoneId=3'));
    await d.delete(recursive: true);
  });
}
