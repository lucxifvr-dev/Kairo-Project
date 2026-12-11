import 'ui/kit.dart' show K;
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'actions/actions.dart' as act;
import 'ai/chain.dart';
import 'app_paths.dart';
import 'error_log.dart';
import 'prefs.dart';
import 'ui/app.dart';
import 'ui/guard.dart';
import 'ui/lock.dart';
import 'ui/titlebar.dart';
import 'ui/vis.dart';

/// `kairo.exe --ai-selftest`: prueba real de cada IA configurada (2 turnos con las herramientas
/// reales, sin ejecutar nada en el PC) y guarda el informe en %APPDATA%\Kairo\ai_selftest.txt.
Future<void> _selfTest() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ch = AiChain();
  await ch.load();
  ch.probeTools = act.Actions.declarationsFor('volumen');
  final out = StringBuffer('Autoprueba de IAs · ${DateTime.now()}\n');
  for (final c in ch.cfgs.value) {
    final t0 = DateTime.now();
    final st = c.enabled ? await ch.check(c.id, full: true) : 'Desactivada';
    final s = ch.states.value[c.id];
    out.writeln('${c.name.padRight(20)} ${st.padRight(30)} ${DateTime.now().difference(t0).inSeconds}s  ${s?.note ?? ''}');
  }
  final f = File('$appDataBase${Platform.pathSeparator}Kairo${Platform.pathSeparator}ai_selftest.txt');
  await f.writeAsString(out.toString());
  exit(0);
}

Future<void> main(List<String> args) async {
  final minimized = args.contains('--minimized');
  if (args.contains('--ai-selftest')) return _selfTest();
  // Cualquier error no controlado se registra en errors.log (sin datos sensibles) en vez de perderse.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    if (Platform.isWindows) {
      // Windows busca programas también en la carpeta de trabajo: que sea la de Kairo y no, por ejemplo, Descargas.
      try {
        Directory.current = File(Platform.resolvedExecutable).parent;
      } catch (_) {}
    }
    bootBegin(); // modo seguro si los últimos 3 arranques fallaron
    Timer(const Duration(seconds: 45), bootOk);
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      ErrorLog.write(d.exception, d.stack, 'flutter');
    };
    PlatformDispatcher.instance.onError = (e, s) {
      ErrorLog.write(e, s, 'platform');
      return true;
    };
    await Prefs.instance.load();
    await K.loadSystemAccent();
    K.setCustom(Color(Prefs.instance.customAccent));
    // Caché de imágenes acotada (capturas, iconos): menos RAM en equipos modestos.
    PaintingBinding.instance.imageCache
      ..maximumSize = 60
      ..maximumSizeBytes = 24 << 20;
    await Guard.instance.load(); // si hay PIN, la ventana nace pequeña
    await setupWindow(hidden: minimized);
    LockWindow.instance.start();
    runApp(const KairoApp());
    Vis.start(hidden: minimized);
  }, (e, s) => ErrorLog.write(e, s, 'zona'));
}
