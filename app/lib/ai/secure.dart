import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacén seguro con accesos en serie (uno a la vez), para evitar accesos
/// simultáneos al almacén nativo de Windows.
class SerialStorage {
  final _s = const FlutterSecureStorage();
  Future<void> _tail = Future<void>.value();

  Future<T> _run<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        c.complete(await f());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<String?> read({required String key}) => _run(() => _s.read(key: key));
  Future<void> write({required String key, required String? value}) => _run(() => _s.write(key: key, value: value));
  Future<void> delete({required String key}) => _run(() => _s.delete(key: key));
}
