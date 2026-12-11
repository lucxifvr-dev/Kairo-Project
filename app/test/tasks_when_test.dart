import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/actions/actions.dart';
import 'package:kairo/net/host.dart' show projectFromTitle;

void main() {
  final now = DateTime(2026, 12, 10, 15, 0);
  test('fechas de tareas', () {
    expect(parseWhen('18:30', now), DateTime(2026, 12, 10, 18, 30));
    expect(parseWhen('10:00', now), DateTime(2026, 12, 11, 10, 0)); // ya pasó hoy → mañana
    expect(parseWhen('mañana 9:00', now), DateTime(2026, 12, 11, 9, 0));
    expect(parseWhen('mañana a las 9:15', now), DateTime(2026, 12, 11, 9, 15));
    expect(parseWhen('2026-12-24 10:00', now), DateTime(2026, 12, 24, 10, 0));
    expect(parseWhen('en 2 horas', now), DateTime(2026, 12, 10, 17, 0));
    expect(parseWhen('en 30 min', now), DateTime(2026, 12, 10, 15, 30));
    expect(parseWhen('cuando sea', now), isNull);
    expect(parseWhen('', now), isNull);
  });
  test('proyecto según el título del editor', () {
    expect(projectFromTitle('host.dart - Kairo Project - Visual Studio Code'), 'Kairo Project');
    expect(projectFromTitle('● main.dart - app - Visual Studio Code'), 'app');
    expect(projectFromTitle('kairo – MainActivity.kt [kairo.app.main]'), null);
    expect(projectFromTitle('kairo – MainActivity.kt - Android Studio'), 'kairo');
    expect(projectFromTitle('MiSolucion - Microsoft Visual Studio'), 'MiSolucion');
    expect(projectFromTitle('YouTube - Thorium'), null);
  });
}
