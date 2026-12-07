import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Preferencias de interfaz (tema, tamaño de texto y contraste), guardadas en el almacén seguro.
class Prefs extends ChangeNotifier {
  Prefs._();
  static final instance = Prefs._();
  static const _st = FlutterSecureStorage();

  double textScale = 1.0;
  bool contrast = false;
  ThemeMode mode = ThemeMode.dark;
  int palette = 0;
  bool dense = false, sounds = true, reduceMotion = false;
  String lang = 'es';

  Future<void> load() async {
    try {
      textScale = (double.tryParse(await _st.read(key: 'k_tscale') ?? '') ?? 1.0).clamp(0.85, 1.4);
      contrast = await _st.read(key: 'k_contrast') == '1';
      palette = int.tryParse(await _st.read(key: 'k_pal') ?? '') ?? 0;
      dense = await _st.read(key: 'k_dense') == '1';
      sounds = await _st.read(key: 'k_snd') != '0';
      // Modo ligero por defecto en equipos modestos (≤ 4 hilos): menos animaciones = menos CPU/GPU.
      final m = await _st.read(key: 'k_motion');
      reduceMotion = m == null ? Platform.numberOfProcessors <= 4 : m == '1';
      lang = await _st.read(key: 'k_lang') == 'en' ? 'en' : 'es';
      mode = switch (await _st.read(key: 'k_theme')) { 'light' => ThemeMode.light, 'system' => ThemeMode.system, _ => ThemeMode.dark };
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _w(String k, String v) async {
    notifyListeners();
    try {
      await _st.write(key: k, value: v);
    } catch (_) {}
  }

  Future<void> setScale(double v) {
    textScale = v;
    return _w('k_tscale', '$v');
  }

  Future<void> setContrast(bool v) {
    contrast = v;
    return _w('k_contrast', v ? '1' : '0');
  }

  Future<void> setPalette(int v) {
    palette = v;
    return _w('k_pal', '$v');
  }

  Future<void> setDense(bool v) {
    dense = v;
    return _w('k_dense', v ? '1' : '0');
  }

  Future<void> setSounds(bool v) {
    sounds = v;
    return _w('k_snd', v ? '1' : '0');
  }

  Future<void> setReduceMotion(bool v) {
    reduceMotion = v;
    return _w('k_motion', v ? '1' : '0');
  }

  Future<void> setLang(String v) {
    lang = v == 'en' ? 'en' : 'es';
    return _w('k_lang', lang);
  }

  Future<void> setMode(ThemeMode m) {
    mode = m;
    return _w('k_theme', m.name);
  }
}
