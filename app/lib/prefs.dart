import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Preferencias de interfaz (tema, tamaño de texto y contraste), guardadas en el almacén seguro.
class Prefs extends ChangeNotifier {
  Prefs._();
  static final instance = Prefs._();
  static const _st = FlutterSecureStorage();

  double textScale = 1.0;
  /// Tamaño de toda la interfaz (botones, márgenes y textos).
  double uiScale = 1.0;
  String dailySeen = ''; // último día en que se abrió el resumen
  bool contrast = false;
  ThemeMode mode = ThemeMode.dark;
  /// Tema «Por hora»: claro de 07:00 a 19:00 y oscuro el resto (se cambia solo, sin reiniciar).
  bool byHour = false;
  Timer? _hourT;
  bool _lastDay = false;

  static bool isDay([DateTime? t]) {
    final h = (t ?? DateTime.now()).hour;
    return h >= 7 && h < 19;
  }

  /// Tema que se aplica de verdad.
  ThemeMode get effectiveMode => byHour ? (isDay() ? ThemeMode.light : ThemeMode.dark) : mode;

  /// Clave del selector de Ajustes: dark, light, system o hour.
  String get themeKey => byHour ? 'hour' : mode.name;

  void _watchHour() {
    _hourT?.cancel();
    if (!byHour) return;
    _lastDay = isDay();
    _hourT = Timer.periodic(const Duration(minutes: 1), (_) {
      if (isDay() != _lastDay) {
        _lastDay = isDay();
        notifyListeners();
      }
    });
  }

  Future<void> setThemeKey(String k) async {
    byHour = k == 'hour';
    if (!byHour) mode = switch (k) { 'light' => ThemeMode.light, 'system' => ThemeMode.system, _ => ThemeMode.dark };
    _watchHour();
    await _w('k_theme', byHour ? 'hour' : mode.name);
  }
  int palette = 0;
  bool dense = false, sounds = true, reduceMotion = false, speakReplies = false;
  String lang = 'es';
  /// Color propio (ARGB), tu nombre para el saludo y atajos de texto («/gg» → frase).
  int customAccent = 0xFFA9C3FF;
  String userName = '';
  Map<String, String> snippets = {};

  Future<void> load() async {
    try {
      textScale = (double.tryParse(await _st.read(key: 'k_tscale') ?? '') ?? 1.0).clamp(0.75, 1.5);
      final desk = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
      uiScale = (double.tryParse(await _st.read(key: 'k_ui') ?? '') ?? (desk ? .9 : 1.0)).clamp(0.6, 1.4);
      dailySeen = await _st.read(key: 'k_daily') ?? '';
      contrast = await _st.read(key: 'k_contrast') == '1';
      palette = int.tryParse(await _st.read(key: 'k_pal') ?? '') ?? 0;
      dense = await _st.read(key: 'k_dense') == '1';
      sounds = await _st.read(key: 'k_snd') != '0';
      speakReplies = await _st.read(key: 'k_speak') == '1';
      // Modo ligero por defecto en equipos modestos (≤ 4 hilos): menos animaciones = menos CPU/GPU.
      final m = await _st.read(key: 'k_motion');
      reduceMotion = m == null ? Platform.numberOfProcessors <= 4 : m == '1';
      // Estreno del diseño nuevo (una vez): letra M, contraste y separación normales, luz azul. Luego mandan tus cambios.
      if (await _st.read(key: 'k_design') != '5') {
        textScale = 1;
        contrast = dense = false;
        palette = 0;
        for (final (k, v) in const [('k_tscale', '1.0'), ('k_contrast', '0'), ('k_dense', '0'), ('k_pal', '0'), ('k_design', '5')]) {
          await _st.write(key: k, value: v);
        }
      }
      lang = await _st.read(key: 'k_lang') == 'en' ? 'en' : 'es';
      customAccent = int.tryParse(await _st.read(key: 'k_custom') ?? '') ?? customAccent;
      userName = await _st.read(key: 'k_name') ?? '';
      try {
        snippets = Map<String, String>.from(jsonDecode(await _st.read(key: 'k_snip') ?? '{}') as Map);
      } catch (_) {}
      final th = await _st.read(key: 'k_theme');
      byHour = th == 'hour';
      mode = switch (th) { 'light' => ThemeMode.light, 'system' => ThemeMode.system, _ => ThemeMode.dark };
      _watchHour();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _w(String k, String v) async {
    notifyListeners();
    try {
      await _st.write(key: k, value: v);
    } catch (_) {}
  }

  Future<void> setUiScale(double v) {
    uiScale = v;
    return _w('k_ui', '$v');
  }

  Future<void> setDailySeen(String v) {
    dailySeen = v;
    return _w('k_daily', v);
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

  Future<void> setSpeakReplies(bool v) {
    speakReplies = v;
    return _w('k_speak', v ? '1' : '0');
  }

  Future<void> setReduceMotion(bool v) {
    reduceMotion = v;
    return _w('k_motion', v ? '1' : '0');
  }

  Future<void> setCustomAccent(int argb) {
    customAccent = argb;
    palette = 6;
    unawaited(_w('k_pal', '6'));
    return _w('k_custom', '$argb');
  }

  Future<void> setUserName(String v) {
    userName = v.trim().length > 30 ? v.trim().substring(0, 30) : v.trim();
    return _w('k_name', userName);
  }

  Future<void> setSnippets(Map<String, String> m) {
    snippets = m;
    return _w('k_snip', jsonEncode(m));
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
