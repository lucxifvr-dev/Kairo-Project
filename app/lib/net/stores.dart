import '../app_paths.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'pairing.dart' show b64url, randomBytes;

String get kairoDir => '${appDataBase}${Platform.pathSeparator}Kairo';

/// Lista JSON persistente sencilla en %APPDATA%\Kairo\<name>.json (escritura atómica).
class JsonList {
  JsonList(this.name, {this.max = 500});
  final String name;
  final int max;
  final items = ValueNotifier<List<Map<String, dynamic>>>([]);
  bool _ready = false;
  File get _f => File('$kairoDir${Platform.pathSeparator}$name.json');

  Future<void> load() async {
    if (_ready) return;
    _ready = true;
    try {
      if (await _f.exists()) {
        items.value = [for (final x in jsonDecode(await _f.readAsString()) as List) Map<String, dynamic>.from(x as Map)];
      }
    } catch (_) {}
  }

  Future<void> save() async {
    await _f.parent.create(recursive: true);
    final tmp = File('${_f.path}.tmp');
    await tmp.writeAsString(jsonEncode(items.value));
    await tmp.rename(_f.path);
  }

  Future<Map<String, dynamic>> add(Map<String, dynamic> m) async {
    await load();
    final e = {'id': b64url(randomBytes(6)), 'ts': DateTime.now().millisecondsSinceEpoch, ...m};
    var l = [...items.value, e];
    if (l.length > max) l = l.sublist(l.length - max);
    items.value = l;
    await save();
    return e;
  }

  Future<void> clear() async {
    await load();
    items.value = [];
    await save();
  }

  Future<bool> remove(String id) async {
    await load();
    final n = items.value.length;
    items.value = items.value.where((x) => x['id'] != id).toList();
    if (items.value.length == n) return false;
    await save();
    return true;
  }

  Future<bool> update(String id, Map<String, dynamic> patch) async {
    await load();
    var found = false;
    items.value = [
      for (final x in items.value)
        if (x['id'] == id) ...[{...x, ...patch}] else x
    ];
    found = items.value.any((x) => x['id'] == id);
    if (found) await save();
    return found;
  }
}

/// Núcleo compartido entre el anfitrión y las herramientas: notas, recetas, sesiones,
/// temporizadores y vigilantes. El anfitrión conecta [notify] a sus avisos al móvil.
class Hub {
  Hub._();
  static final instance = Hub._();

  final notes = JsonList('notes', max: 300);
  final tasks = JsonList('tasks', max: 500); // tareas: text, done, due (ms), reminded
  final recipes = JsonList('recipes', max: 60);
  final sessions = JsonList('sessions', max: 300); // conexiones e intentos fallidos
  final suggestions = JsonList('mem_suggestions', max: 30);

  /// Avisos al móvil y al escritorio (lo asigna el anfitrión).
  void Function(String text) notify = (_) {};

  /// Ejecutar una orden en un chat nuevo (para «cuando termine X, haz Y»; lo asigna el anfitrión).
  Future<void> Function(String order)? runOrder;

  /// Ejecutar una receta por nombre (lo asigna el anfitrión).
  Future<String> Function(String name)? runRecipe;

  /// Temporizadores y vigilantes activos (en memoria; se pierden al cerrar Kairo).
  final timers = ValueNotifier<List<Map<String, Object?>>>([]);
  final _live = <String, Timer>{};

  Future<void> loadAll() async {
    await notes.load();
    await tasks.load();
    await recipes.load();
    await sessions.load();
    await suggestions.load();
    if (recipes.items.value.isEmpty) {
      for (final r in _defaultRecipes) {
        await recipes.add(r);
      }
    }
  }

  static const _defaultRecipes = [
    {
      'name': 'Modo juego',
      'icon': 'bolt',
      'steps': ['Pon el plan de energía en alto rendimiento', 'Sube el volumen al 60 %', 'Abre Discord'],
    },
    {
      'name': 'Después de jugar',
      'icon': 'restore',
      'steps': ['Pon el plan de energía en equilibrado', 'Baja el volumen al 30 %'],
    },
    {
      'name': 'Modo estudio',
      'icon': 'note',
      'steps': ['Baja el volumen al 20 %', 'Inicia un pomodoro de 25 minutos con 5 de descanso'],
    },
    {
      'name': 'Modo dormir',
      'icon': 'clock',
      'steps': ['Baja el volumen al 10 %', 'Recuérdame en 30 minutos apagar la PC'],
    },
  ];

  String addTimer(String label, Duration d, {String? done}) {
    final id = b64url(randomBytes(5));
    final end = DateTime.now().add(d);
    timers.value = [...timers.value, {'id': id, 'label': label, 'end': end.millisecondsSinceEpoch}];
    _live[id] = Timer(d, () {
      _drop(id);
      notify(done ?? '⏰ $label');
    });
    return id;
  }

  void _drop(String id) {
    _live.remove(id)?.cancel();
    timers.value = timers.value.where((t) => t['id'] != id).toList();
  }

  bool cancelTimer(String id) {
    if (!_live.containsKey(id)) return false;
    _drop(id);
    return true;
  }

  /// Pomodoro: alterna trabajo/descanso y avisa en cada cambio.
  String pomodoro(int work, int rest, int rounds) {
    final id = b64url(randomBytes(5));
    var i = 0;
    final total = Duration(minutes: (work + rest) * rounds);
    timers.value = [...timers.value, {'id': id, 'label': 'Pomodoro $work/$rest ×$rounds', 'end': DateTime.now().add(total).millisecondsSinceEpoch}];
    void phase(bool working) {
      if (!_live.containsKey(id) && i > 0) return;
      final d = Duration(minutes: working ? work : rest);
      _live[id] = Timer(d, () {
        if (working) {
          notify('🍅 Pomodoro ${i + 1}/$rounds terminado: descansa $rest min');
          phase(false);
        } else {
          i++;
          if (i >= rounds) {
            _drop(id);
            notify('🍅 Pomodoro completo: $rounds rondas');
          } else {
            notify('🍅 A trabajar: ronda ${i + 1}/$rounds');
            phase(true);
          }
        }
      });
    }

    phase(true);
    return id;
  }

  /// Vigilante: comprueba [test] cada [every] hasta que devuelva true (máx. [max]).
  String watch(String label, Future<bool> Function() test,
      {Duration every = const Duration(seconds: 20), Duration max = const Duration(hours: 6), String? then}) {
    final id = b64url(randomBytes(5));
    final until = DateTime.now().add(max);
    timers.value = [...timers.value, {'id': id, 'label': 'Vigilando: $label', 'end': until.millisecondsSinceEpoch}];
    var busy = false;
    _live[id] = Timer.periodic(every, (t) async {
      if (busy) return;
      busy = true;
      try {
        if (DateTime.now().isAfter(until)) {
          _drop(id);
          notify('Dejé de vigilar «$label» (pasaron ${max.inHours} h)');
        } else if (await test()) {
          _drop(id);
          notify('🔔 $label');
          if (then != null && then.isNotEmpty) await runOrder?.call(then);
        }
      } catch (_) {}
      busy = false;
    });
    return id;
  }
}

/// Ajustes del anfitrión (no secretos) en %APPDATA%\Kairo\settings.json.
class HostSettings {
  HostSettings._();
  static final instance = HostSettings._();
  final values = ValueNotifier<Map<String, dynamic>>({});
  File get _f => File('$kairoDir${Platform.pathSeparator}settings.json');
  bool _ready = false;

  static const defaults = <String, dynamic>{
    'city': '', // ciudad para el clima (Open-Meteo)
    'tone': 'breve', // breve | amable | hacker | profesor | ensename
    'custom': '', // instrucciones propias
    'redact': true, // ocultar datos sensibles antes de enviarlos a la IA
    'autoDeleteDays': 0, // 0 = nunca
    'smartRoute': true, // elegir IA según la tarea
    'ollamaAuto': true, // abrir Ollama si las demás fallan
    'memSuggest': true, // proponer recuerdos
    'remoteInput': false, // permitir ratón/teclado y ver pantalla desde el móvil
    'anydesk': false, // permitir aceptar AnyDesk pedido desde el móvil
    'morning': true, // resumen de la mañana al arrancar
    'morningDay': '',
    'onboarded': false,
    'screenShot': true, // permitir capturas de la ventana si la lectura de botones no basta
    'autoBackup': true, // copia automática diaria
    'alertUnlock': true, // avisar al móvil cuando alguien desbloquea la PC o inicia sesión
    'healthAlerts': true, // disco casi lleno, batería baja, CPU al máximo
    'memAskDay': '', // último día en que se buscó algo que recordar
    'weekly': true, // resumen semanal los lunes (sin IA)
    'saverOnUnplug': false, // portátiles: plan «ahorro» al desenchufar y «equilibrado» al volver a enchufar
    'presentAuto': true, // modo presentación automático (pantalla completa o presentación de Windows)
    'clipHistory': true, // últimas 20 cosas copiadas, solo en memoria
    'dailySummary': false, // resumen del día a las 21:30 (sin IA)
    'netAlerts': true, // aviso cuando se cae internet y cuando vuelve
    'secAlerts': true, // aviso de programas nuevos instalados o nuevos en el inicio de Windows
    'lanAlerts': false, // aviso de dispositivos nuevos en tu red local
    'eyeBreak': false, // regla 20-20-20
    'water': false, // beber agua cada hora
    'posture': false, // postura cada 45 min
    'bedtime': '', // hora de dormir (HH:MM) o vacío
    'nightOff': false, // apagar la PC de madrugada si nadie la usa
    'nightOffAt': '01:00',
    'dnd': false, // No molestar: sin avisos al móvil entre dndFrom y dndTo
    'dndFrom': '23:00',
    'dndTo': '07:00',
    'weekKey': '',
    'lang': 'es', // idioma de las respuestas de la IA (es | en)
  };

  Future<void> load() async {
    if (_ready) return;
    _ready = true;
    try {
      if (await _f.exists()) values.value = Map<String, dynamic>.from(jsonDecode(await _f.readAsString()) as Map);
      // La dirección de las actualizaciones va fija en el programa: ya no es un ajuste que otro dispositivo pueda cambiar.
      if (values.value.containsKey('updateUrl')) values.value = {...values.value}..remove('updateUrl');
    } catch (_) {}
  }

  T get<T>(String k) {
    final v = values.value[k] ?? defaults[k];
    return v as T;
  }

  Map<String, dynamic> get all => {...defaults, ...values.value};

  /// Solo se aceptan claves conocidas y del mismo tipo que su valor por defecto.
  Future<bool> set(String k, Object? v) async {
    if (!defaults.containsKey(k) || v == null || v.runtimeType != defaults[k].runtimeType) return false;
    if (v is String && v.length > 2000) return false;
    values.value = {...values.value, k: v};
    await _f.parent.create(recursive: true);
    await _f.writeAsString(jsonEncode(values.value));
    return true;
  }
}

final _rxMail = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
final _rxCard = RegExp(r'\b(?:\d[ -]?){13,19}\b');
final _rxIban = RegExp(r'\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){3,7}\b');
final _rxPhone = RegExp(r'(?<![\w:./])\+?\d[\d \-]{7,}\d(?![\w:./])');

/// Oculta correos, IBAN, números de tarjeta y teléfonos antes de enviar texto a una IA externa.
String redactSensitive(String t) => t
    .replaceAll(_rxMail, '[correo oculto]')
    .replaceAll(_rxIban, '[IBAN oculto]')
    .replaceAll(_rxCard, '[número oculto]')
    .replaceAll(_rxPhone, '[teléfono oculto]');


/// ¿Está [now] dentro del rango «HH:MM–HH:MM»? Si el inicio es mayor que el fin, el rango cruza la medianoche.
bool dndActive(String from, String to, DateTime now) {
  int? m(String t) {
    final p = t.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), mi = int.tryParse(p[1]);
    if (h == null || mi == null || h < 0 || h > 23 || mi < 0 || mi > 59) return null;
    return h * 60 + mi;
  }

  final a = m(from), b = m(to);
  if (a == null || b == null || a == b) return false;
  final n = now.hour * 60 + now.minute;
  return a < b ? (n >= a && n < b) : (n >= a || n < b);
}
