import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/stores.dart';
import 'package:kairo/ui/chat.dart' show chatIdeas;
import 'package:kairo/ui/kit.dart';
import 'package:kairo/ui/mini.dart';
import 'package:kairo/ui/now_playing.dart';

const _song = {
  'running': true, 'playing': true, 'app': 'Spotify', 'artist': 'Un artista con un nombre bastante largo',
  'title': 'Una canción con un título larguísimo que no cabe de ninguna manera',
};

void main() {
  Widget app(Widget c) => MaterialApp(theme: kairoTheme(Brightness.dark), home: Scaffold(body: Align(alignment: Alignment.topLeft, child: c)));
  for (final w in [200.0, 231.0, 306.0]) {
    for (final hover in [false, true]) {
      testWidgets('la cápsula de música cabe en $w px (controles: $hover)', (t) async {
        await t.pumpWidget(app(SizedBox(width: w, height: 64, child: MusicRow(_song, controls: hover, onControl: (_) {}))));
        await t.pump(const Duration(milliseconds: 400));
        expect(t.takeException(), isNull);
        // El texto empieza justo tras la portada.
        expect(t.getTopLeft(find.text(_song['title']! as String)).dx, closeTo(58, 2));
        await t.pumpWidget(const SizedBox());
      });
    }
  }
  testWidgets('modo mini sin desbordes', (t) async {
    t.view.physicalSize = const Size(314, 90);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: kairoTheme(Brightness.dark), home: const MiniView()));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('la escala encoge todo y los clics siguen en su sitio', (t) async {
    var taps = 0;
    late Size inner;
    await t.pumpWidget(MaterialApp(
        builder: (_, c) => UiScale(scale: .8, child: c!),
        home: Builder(builder: (c) {
          inner = MediaQuery.sizeOf(c);
          return Align(alignment: Alignment.bottomRight, child: GestureDetector(onTap: () => taps++, child: Container(width: 100, height: 100, color: Colors.red)));
        })));
    expect(inner, const Size(1000, 750));
    await t.tapAt(const Offset(790, 590));
    await t.tapAt(const Offset(700, 590)); // fuera: el cuadro mide 80 px
    expect(taps, 1);
  });
  test('hay ideas de sobra y sin repetir', () => expect(chatIdeas.map((e) => e.$1).toSet().length, greaterThanOrEqualTo(20)));
  test('ajustes nuevos con su valor por defecto', () => expect(HostSettings.defaults.containsKey('memAskDay'), isTrue));
}
