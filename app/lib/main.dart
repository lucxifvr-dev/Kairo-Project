import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'actions/actions.dart' as act;
import 'ai/chain.dart';
import 'error_log.dart';
import 'prefs.dart';
import 'ui/app.dart';
import 'ui/titlebar.dart';

/// `kairo.exe --ai-selftest`: prueba real de cada IA configurada (2 turnos con las herramientas
/// reales, sin ejecutar nada en el PC) y guarda el informe en %APPDATA%\Kairo\ai_selftest.txt.
Future<void> _selfTest() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ch = AiChain();
  await ch.load();
  ch.probeTools = act.Actions.declarations;
  final out = StringBuffer('Autoprueba de IAs · ${DateTime.now()}\n');
  for (final c in ch.cfgs.value) {
    final t0 = DateTime.now();
    final st = c.enabled ? await ch.check(c.id, full: true) : 'Desactivada';
    final s = ch.states.value[c.id];
    out.writeln('${c.name.padRight(20)} ${st.padRight(30)} ${DateTime.now().difference(t0).inSeconds}s  ${s?.note ?? ''}');
  }
  final f = File('${Platform.environment['APPDATA']}\\Kairo\\ai_selftest.txt');
  await f.writeAsString(out.toString());
  exit(0);
}

Future<void> main(List<String> args) async {
  if (args.contains('--ai-selftest')) return _selfTest();
  // Cualquier error no controlado se registra en errors.log (sin datos sensibles) en vez de perderse.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      ErrorLog.write(d.exception, d.stack, 'flutter');
    };
    PlatformDispatcher.instance.onError = (e, s) {
      ErrorLog.write(e, s, 'platform');
      return true;
    };
    await Prefs.instance.load();
    // Caché de imágenes acotada (capturas, iconos): menos RAM en equipos modestos.
    PaintingBinding.instance.imageCache
      ..maximumSize = 60
      ..maximumSizeBytes = 24 << 20;
    await setupWindow();
    runApp(const KairoApp());
  }, (e, s) => ErrorLog.write(e, s, 'zona'));
}
