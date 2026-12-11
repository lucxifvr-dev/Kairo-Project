import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/chat/chat_store.dart';

void main() {
  Map<String, dynamic> chat(List<(String, String)> l) => {'messages': [for (final (r, t) in l) {'role': r, 'text': t}]};

  test('resumen de un chat: vacío, corto y largo', () {
    expect(ChatStore.lastOf(chat([]))['last'], ''); // recién creado
    expect(ChatStore.lastOf(chat([('user', 'hola')]))['last'], '');
    expect(ChatStore.lastOf(chat([('user', 'hola'), ('model', '¡Hola!')]))['last'], '¡Hola!');
    expect(ChatStore.lastOf(chat([('user', 'sube'), ('action', '✓ Volumen al 40 %')]))['last'], 'Volumen al 40 %');
    final l = ChatStore.lastOf(chat([('user', 'x'), ('model', 'Dura doce meses en total. Hay que avisar 30 días antes.')]));
    expect(l['last'], 'Dura doce meses en total');
  });
}
