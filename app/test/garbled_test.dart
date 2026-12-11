import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/actions/actions.dart';
import 'package:kairo/ai/types.dart';

void main() {
  test('detecta respuestas descontroladas y respeta las normales', () {
    expect(garbled('Listo! El ... … … … … …………………… … ... …… ...…… … … …\n\n¡ …\n\n...'), isTrue);
    expect(garbled('Claro ${'bla1 ' * 30}'), isTrue);
    expect(garbled('Listo. Volumen al 30 %.'), isFalse);
    expect(garbled('Mmm... déjame pensar... creo que sí... aunque no estoy seguro... ¿lo miramos juntos?'), isFalse);
    expect(garbled('| a | b |\n|-----------------------------|-----------------------------|\n| 1000000000000 | 2 |'), isFalse);
    expect(garbled('El resultado es 100000000000000000000000000000000000000'), isFalse);
  });
  test('una orden sencilla no gasta una segunda petición', () {
    expect(quickDone('podes bajar el volumen ?', ['set_volume']), isTrue);
    expect(quickDone('abre spotify y pon algo tranquilo', ['open_app']), isFalse);
    expect(quickDone('¿qué tiempo hace?', ['get_weather']), isFalse);
    expect(quickDone('baja el volumen', ['set_volume', 'get_volume']), isFalse);
    expect(quickReply(['Volumen ajustado a 30 % (comprobado)']), 'Listo. Volumen ajustado a 30 %.');
  });
}
