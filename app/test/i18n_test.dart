import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/prefs.dart';
import 'package:kairo/ui/i18n.dart';

void main() {
  setUp(() => Prefs.instance.lang = 'en');
  tearDown(() => Prefs.instance.lang = 'es');

  test('frases con números y nombres', () {
    expect(tr('Quedan 19 min'), '19 min left');
    expect(tr('Se conectó 13 veces'), 'Connected 13 times');
    expect(tr('Ayer 19:11'), 'Yesterday 19:11');
    expect(tr('Apagar con la huella'), 'Shut down with fingerprint');
    expect(tr('Última copia hoy a las 08:50'), 'Last backup today at 08:50');
    expect(tr('¿Quitar tu móvil?'), 'Remove your phone?');
    expect(tr('Mínima 9°, máxima 16°'), 'Low 9°, high 16°');
    expect(tr('Comprar tinta negra'), 'Comprar tinta negra'); // lo del usuario no se toca
  });

  test('todo texto fijo de la interfaz tiene traducción', () {
    final rx = RegExp(r"\b(?:KText|SettingRow|Btn|Section|Empty|PhoneRow|toast|tr)\((?:\s*(?:context|ctx|c|KI\.\w+),)?\s*'((?:[^'\\$\n]|\\.)+)'");
    final miss = <String>{};
    for (final f in Directory('lib/ui').listSync().whereType<File>()) {
      for (final m in rx.allMatches(f.readAsStringSync())) {
        final t = m[1]!.replaceAll(r'\n', '\n').replaceAll(r'\\', r'\');
        if (tr(t) == t && RegExp('[a-záéíóú]{3}').hasMatch(t)) miss.add('${f.uri.pathSegments.last}: $t');
      }
    }
    expect(miss.where((m) => !RegExp(r': (General|Normal|Color|Pomodoro|Spotify|No|Audio|Kairo.*|\.lucxifvr_|1\. Entra en developer.*)$', dotAll: true).hasMatch(m)), isEmpty);
  });
}
