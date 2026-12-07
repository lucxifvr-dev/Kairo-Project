import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'stores.dart';

/// Copia de seguridad cifrada con contraseña (AES-256-GCM, clave derivada con PBKDF2-HMAC-SHA256,
/// 200 000 iteraciones y sal aleatoria). Incluye chats, memoria, notas, recetas, tareas y ajustes.
/// NO incluye claves de API, tokens ni dispositivos vinculados (eso no debe salir de la PC).
class SecureBackup {
  static const _files = ['memory.json', 'notes.json', 'recipes.json', 'schedule.json', 'settings.json', 'budget.json', 'ai_chain.json'];
  static const _magic = 'KAIROBK1';

  static Future<SecretKey> _key(String pass, List<int> salt) =>
      Pbkdf2.hmacSha256(iterations: 200000, bits: 256).deriveKeyFromPassword(password: pass, nonce: salt);

  /// Crea el archivo cifrado y devuelve su ruta.
  static Future<String> export(String password, String outDir) async {
    if (password.length < 8) throw ArgumentError('La contraseña debe tener al menos 8 caracteres');
    final sep = Platform.pathSeparator;
    final data = <String, Object?>{};
    for (final f in _files) {
      final file = File('$kairoDir$sep$f');
      if (await file.exists()) data[f] = await file.readAsString();
    }
    final chats = <String, String>{};
    final cd = Directory('$kairoDir${sep}chats');
    if (await cd.exists()) {
      await for (final e in cd.list()) {
        if (e is File && e.path.endsWith('.json')) chats[e.path.split(sep).last] = await e.readAsString();
      }
    }
    data['chats'] = chats;
    final plain = utf8.encode(jsonEncode({'version': 1, 'created': DateTime.now().toIso8601String(), 'data': data}));
    final salt = SecretKeyData.random(length: 16).bytes;
    final aes = AesGcm.with256bits();
    final box = await aes.encrypt(gzip.encode(plain), secretKey: await _key(password, salt));
    final out = BytesBuilder()
      ..add(ascii.encode(_magic))
      ..add(salt)
      ..add(box.nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    await Directory(outDir).create(recursive: true);
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final path = '$outDir${sep}kairo_copia_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.kbk';
    await File(path).writeAsBytes(out.toBytes());
    return path;
  }

  /// Descifra y restaura. Antes guarda una copia sin cifrar de lo actual en «antes_de_restaurar».
  /// Devuelve cuántos chats restauró. Lanza StateError si la contraseña es incorrecta o el archivo está dañado.
  static Future<int> import(String path, String password) async {
    final b = await File(path).readAsBytes();
    if (b.length < 8 + 16 + 12 + 16 || ascii.decode(b.sublist(0, 8), allowInvalid: true) != _magic) {
      throw StateError('No es una copia de Kairo');
    }
    final salt = b.sublist(8, 24), nonce = b.sublist(24, 36), mac = b.sublist(36, 52), ct = b.sublist(52);
    final List<int> plain;
    try {
      plain = gzip.decode(await AesGcm.with256bits().decrypt(SecretBox(ct, nonce: nonce, mac: Mac(mac)), secretKey: await _key(password, salt)));
    } on SecretBoxAuthenticationError {
      throw StateError('Contraseña incorrecta o archivo modificado');
    }
    final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    final data = j['data'] as Map<String, dynamic>;
    final sep = Platform.pathSeparator;
    final keep = Directory('$kairoDir${sep}antes_de_restaurar');
    await keep.create(recursive: true);
    for (final f in _files) {
      final cur = File('$kairoDir$sep$f');
      if (await cur.exists()) await cur.copy('${keep.path}$sep$f');
      final v = data[f];
      // Solo nombres conocidos: nunca se escribe fuera de la carpeta de Kairo.
      if (v is String) await cur.writeAsString(v);
    }
    var n = 0;
    final cd = Directory('$kairoDir${sep}chats');
    await cd.create(recursive: true);
    for (final e in ((data['chats'] as Map?) ?? const {}).entries) {
      final name = '${e.key}';
      if (!RegExp(r'^[A-Za-z0-9_-]{6,32}\.json$').hasMatch(name) || e.value is! String) continue;
      await File('${cd.path}$sep$name').writeAsString(e.value as String);
      n++;
    }
    return n;
  }
}
