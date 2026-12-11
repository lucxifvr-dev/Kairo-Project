import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/actions/actions.dart';
import 'package:kairo/ai/chain.dart';

Set<String> names(List<Map<String, dynamic>> l) => {for (final d in l) '${d['name']}'};

void main() {
  test('una charla normal no lleva herramientas', () {
    for (final t in ['Hola que tal', 'Como me siento hoy es raro', '¿Quién fue Einstein?', 'cuéntame un chiste', 'gracias', 'estoy estudiando medicina']) {
      expect(Actions.declarationsFor(t), isEmpty, reason: t);
    }
  });
  test('recordar el nombre solo ofrece la memoria', () {
    for (final t in ['lucxifvr acuerdate', 'Te pedi que te acordaras de mi nombre "lucxifvr"', 'me llamo Ana']) {
      expect(names(Actions.declarationsFor(t)), {'remember', 'forget'}, reason: t);
    }
  });
  test('cada orden trae lo suyo y poco más', () {
    void has(String t, String tool) => expect(names(Actions.declarationsFor(t)), contains(tool), reason: t);
    has('sube el volumen al 40 %', 'set_volume');
    has('abre spotify', 'open_app');
    has('¿cuánto espacio libre tengo en el disco?', 'get_disk_usage');
    has('¿qué canción escuché anoche?', 'listening_history');
    has('limpia mi PC', 'clean_pc');
    has('cuando llegue un PDF a Descargas, avísame', 'create_rule');
    has('mide mi velocidad de internet', 'speed_test');
    has('deshaz eso', 'undo_last');
    has('¿qué tengo en la agenda?', 'agenda');
    has('recuérdame mañana a las 9 llamar al banco', 'set_reminder');
    has('modo concentración 25 minutos', 'focus_mode');
    expect(jsonEncode(Actions.declarationsFor('sube el volumen al 40 %')).length, lessThan(2500));
  });
  test('una continuación corta usa el tema anterior', () {
    expect(names(Actions.declarationsFor('y ahora al 50', prev: 'sube el volumen al 40')), contains('set_volume'));
    expect(Actions.declarationsFor('gracias', prev: 'sube el volumen al 40'), isEmpty);
  });
  test('ninguna herramienta queda inalcanzable', () {
    Actions.screenEnabled.value = true;
    final all = names(Actions.declarations), got = names(Actions.declarationsFor('', force: true));
    final groups = (Actions.declarations.firstWhere((d) => d['name'] == 'load_tools')['parameters'] as Map)['properties']['group']['enum'] as List;
    for (final g in groups) {
      got.addAll(names(Actions.declarationsFor('', force: true, calls: [('load_tools', {'group': g})])));
    }
    expect(all.difference(got), isEmpty);
  });
  test('elección de modelos: diminutos al final y Ministral primero en Mistral', () {
    expect(AiChain.modelSize('liquid/lfm-3-1.7b:free'), 1.7);
    expect(AiChain.scoreModel('liquid/lfm-3-1.7b:free'), lessThan(AiChain.scoreModel('meta/llama-3.3-70b-instruct:free')));
    expect(AiChain.scoreModel('ministral-8b-latest', provider: 'mistral'), greaterThan(AiChain.scoreModel('mistral-large-latest', provider: 'mistral')));
  });
  test('espera que pide el proveedor', () {
    expect(AiError.retryIn('Please try again in 26.685s.'), const Duration(seconds: 28));
    expect(AiError.retryIn('"retryDelay": "31s"'), const Duration(seconds: 32));
    expect(AiError.retryIn('otro error'), isNull);
  });
}
