import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/stores.dart';
import 'package:kairo/prefs.dart';

void main() {
  test('No molestar: rango que cruza la medianoche', () {
    bool at(int h, int m) => dndActive('23:00', '07:00', DateTime(2026, 1, 1, h, m));
    expect(at(23, 0), isTrue);
    expect(at(2, 30), isTrue);
    expect(at(6, 59), isTrue);
    expect(at(7, 0), isFalse);
    expect(at(12, 0), isFalse);
  });
  test('No molestar: rango normal y valores no válidos', () {
    expect(dndActive('13:00', '15:00', DateTime(2026, 1, 1, 14)), isTrue);
    expect(dndActive('13:00', '15:00', DateTime(2026, 1, 1, 16)), isFalse);
    expect(dndActive('25:00', '15:00', DateTime(2026, 1, 1, 14)), isFalse);
    expect(dndActive('10:00', '10:00', DateTime(2026, 1, 1, 10)), isFalse);
  });
  test('Tema por hora', () {
    expect(Prefs.isDay(DateTime(2026, 1, 1, 7)), isTrue);
    expect(Prefs.isDay(DateTime(2026, 1, 1, 18, 59)), isTrue);
    expect(Prefs.isDay(DateTime(2026, 1, 1, 19)), isFalse);
    expect(Prefs.isDay(DateTime(2026, 1, 1, 3)), isFalse);
  });
}
