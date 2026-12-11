import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/actions/actions.dart';
import 'package:kairo/ai/chain.dart';
import 'package:kairo/ai/openai_compat.dart';

void main() {
  test('Z.ai prueba primero el mejor modelo gratuito', () {
    final l = [...OpenAiCompat.zaiFree.reversed]..sort((a, b) => AiChain.scoreModel(b, provider: 'zai').compareTo(AiChain.scoreModel(a, provider: 'zai')));
    expect(l, OpenAiCompat.zaiFree);
    int cf(String m) => AiChain.scoreModel(m, provider: 'cloudflare');
    expect(cf('@cf/zai-org/glm-4.7-flash'), greaterThan(cf('@cf/openai/gpt-oss-120b')));
    expect(cf('@cf/openai/gpt-oss-120b'), greaterThan(cf('@cf/moonshotai/kimi-k2.6')));
  });
  test('entiende «volvelo a subir» aunque haya un gracias en medio', () {
    final p = contextAsk(['baja el volumen a 0', 'gracais rey', 'Volvelo a subir al maximo porfa']);
    expect(p, 'baja el volumen a 0');
    expect(toolTopics('Volvelo a subir al maximo porfa', p), contains('volumen'));
    expect(toolTopics('ponelo como estaba', 'baja el brillo al 20'), contains('sistema'));
    expect(toolTopics('subilo un poco', 'baja el brillo al 20'), contains('sistema'));
    for (final t in ['podrias subirle', 'bajalo', 'subile al 50', 'cerralo']) {
      expect(toolTopics(t), isNotEmpty, reason: t);
    }
  });
  test('la charla sigue sin herramientas', () {
    for (final t in ['gracais rey', 'hola que tal', 'contame algo de historia', 'estoy bajo mucho estres']) {
      expect(toolTopics(t, 'baja el volumen a 0'), isEmpty, reason: t);
    }
  });
  test('detecta que afirma algo que no hizo', () {
    const a = 'volvelo a subir al maximo porfa';
    expect(claimsDone(a, '¡Claro! Volumen al **100%** ya. 🔊 ¿Algo más?'), isTrue);
    expect(claimsDone(a, 'Listo. Volumen ajustado al 100 %.'), isTrue);
    expect(claimsDone('abre spotify', '¡Listo! Spotify está abierto.'), isTrue);
    expect(claimsDone('cierra discord', 'He cerrado Discord.'), isTrue);
    expect(claimsDone('gracias', 'Listo. Volumen ajustado al 100 %.'), isFalse);
    expect(claimsDone('escribe un poema', '¡Listo! Aquí tienes tu poema sobre el mar.'), isFalse);
    expect(claimsDone(a, 'No pude subir el volumen al 100 %.'), isFalse);
    expect(claimsDone('hola', '¡Hola! ¿En qué te ayudo?'), isFalse);
  });
}
