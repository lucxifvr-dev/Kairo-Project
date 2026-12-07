import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

// Comprueba el esquema de cifrado de la copia (AES-256-GCM + PBKDF2) sin tocar los datos reales.
void main() {
  test('cifrado: la contraseña correcta descifra y la incorrecta falla', () async {
    final salt = SecretKeyData.random(length: 16).bytes;
    Future<SecretKey> key(String p) => Pbkdf2.hmacSha256(iterations: 1000, bits: 256).deriveKeyFromPassword(password: p, nonce: salt);
    final aes = AesGcm.with256bits();
    final box = await aes.encrypt(gzip.encode('datos de prueba ñ'.codeUnits), secretKey: await key('clave-correcta'));
    final ok = gzip.decode(await aes.decrypt(box, secretKey: await key('clave-correcta')));
    expect(String.fromCharCodes(ok), 'datos de prueba ñ');
    expect(() async => aes.decrypt(box, secretKey: await key('clave-mala')), throwsA(isA<SecretBoxAuthenticationError>()));
    final tampered = SecretBox([...box.cipherText]..[0] ^= 1, nonce: box.nonce, mac: box.mac);
    expect(() async => aes.decrypt(tampered, secretKey: await key('clave-correcta')), throwsA(isA<SecretBoxAuthenticationError>()));
  });
}
