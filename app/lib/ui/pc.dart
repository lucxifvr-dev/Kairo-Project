import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'app.dart' show Session;
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'vis.dart';

/// Datos en vivo de la PC para todas las pantallas (mismo código en la PC y en el móvil): el día, la música, el sonido,
/// el brillo y los modos. Un solo sondeo compartido, para no repetir consultas.
class PcState extends ChangeNotifier {
  PcState(this.s) {
    _t = Timer.periodic(const Duration(seconds: 4), (_) => _tick());
    s.client.state.addListener(_conn);
    Vis.on.addListener(_seen);
    _sub = s.client.chatChanges.listen((_) => refreshDay());
    _conn();
  }
  final Session s;
  late final Timer _t;
  StreamSubscription<void>? _sub;
  int _n = 0, _sky = 0;
  bool _off = false, _stale = false;

  Map<String, dynamic> day = {};
  Map<String, dynamic>? music, stats;
  double vol = 45, bright = 70;
  bool volOk = false, brightOk = false;
  bool? night;
  List<Map<String, dynamic>> apps = [], outputs = [], mics = [], recipes = [];
  bool soundLoaded = false;

  List<Map<String, dynamic>> _l(Object? v) => [for (final x in (v as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
  List<Map<String, dynamic>> get past => _l(day['past']);
  List<Map<String, dynamic>> get next => _l(day['next']);
  List<Map<String, dynamic>> get notes => _l(day['notes']);
  int? get focusEnd => (day['focus'] as num?)?.toInt();
  int get focusLeft => focusEnd == null ? 0 : ((focusEnd! - DateTime.now().millisecondsSinceEpoch) / 60000).ceil().clamp(0, 999);
  bool get playing => music?['running'] == true;
  int? get memPct {
    final u = stats?['ram_used_mb'] as num?, t = stats?['ram_total_mb'] as num?;
    return u == null || t == null || t == 0 ? null : (u / t * 100).round();
  }

  void changed() {
    if (!_off) notifyListeners();
  }

  /// Al volver a verse: se pone todo al día de una vez.
  void _seen() {
    if (!Vis.on.value || !s.online) return;
    if (_stale || !soundLoaded) {
      _stale = false;
      unawaited(_first());
    } else {
      unawaited(_live());
      unawaited(refreshDay());
    }
  }

  void _conn() {
    if (!s.online) return changed();
    if (!Vis.on.value) {
      _stale = true;
      return;
    }
    unawaited(_first());
  }

  Future<void> _first() async {
    await Future.wait([refreshDay(), _live()]);
    await loadSound();
    await loadModes();
  }

  void _tick() {
    unawaited(Vis.check());
    if (!s.online || !Vis.on.value) return;
    _n++;
    unawaited(_live());
    if (_n % 4 == 0) unawaited(refreshDay());
    if (_n % 20 == 0) unawaited(_volume());
  }

  static bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

  Future<void> _live() async {
    final before = (music, stats);
    try {
      music = await s.client.q('now_playing');
    } catch (_) {}
    try {
      stats = await s.client.q('sys_stats');
    } catch (_) {}
    // Solo se redibuja si algo cambió de verdad.
    if (!_same(before.$1, music) || !_same(before.$2, stats)) changed();
  }

  Future<void> refreshDay() async {
    if (!s.online || !Vis.on.value) return;
    try {
      final d = await s.client.q('day_get');
      // Con la concentración en marcha se redibuja siempre (cuenta los minutos que quedan).
      final same = _same(day, d) && d['focus'] == null;
      day = d;
      if (!same) changed();
      // La primera vez el tiempo llega un poco después: se vuelve a pedir enseguida.
      if (day['weather'] == null && '${day['city'] ?? ''}'.isNotEmpty && _sky++ < 3) Timer(const Duration(seconds: 3), refreshDay);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> run(String name, [Map<String, Object?> args = const {}]) async {
    try {
      return await s.client.q('action_run', {'name': name, 'args': args});
    } catch (_) {
      return null;
    }
  }

  Future<void> _volume() async {
    final v = (await run('get_volume'))?['percent'];
    if (v is num) {
      vol = v.toDouble().clamp(0, 100);
      volOk = true;
      changed();
    }
  }

  /// Volumen, brillo, programas que suenan y dispositivos (de uno en uno: cada consulta abre un proceso en Windows).
  Future<void> loadSound() async {
    await _volume();
    try {
      final x = await s.client.q('pc_extra');
      brightOk = x['brightness'] is num;
      if (brightOk) bright = (x['brightness'] as num).toDouble();
      night = x['night'] as bool?;
    } catch (_) {}
    changed();
    // «thorium» → «Thorium»; Kairo no se sube el volumen a sí mismo.
    apps = [for (final a in _l((await run('list_app_volumes'))?['apps'])) if ('${a['app']}'.toLowerCase() != 'kairo') a];
    changed();
    outputs = _l((await run('list_audio_outputs'))?['outputs']);
    changed();
    mics = _l((await run('list_microphones'))?['microphones']);
    soundLoaded = true;
    changed();
  }

  Future<void> loadModes() async {
    try {
      recipes = await s.client.ql('recipe_list', 'recipes');
      changed();
    } catch (_) {}
  }

  void setVol(double v, {bool send = false}) {
    vol = v;
    changed();
    if (send) unawaited(run('set_volume', {'percent': v.round()}));
  }

  void setBright(double v, {bool send = false}) {
    bright = v;
    changed();
    if (send) unawaited(run('set_brightness', {'percent': v.round()}));
  }

  void setApp(Map<String, dynamic> a, double v, {bool send = false}) {
    a['volume'] = v.round();
    changed();
    if (send) unawaited(run('set_app_volume', {'app': a['app'], 'percent': v.round()}));
  }

  Future<void> setNight(bool v) async {
    night = v;
    changed();
    try {
      night = (await s.client.q('pc_extra', {'night': v}))['night'] as bool? ?? v;
    } catch (_) {}
    changed();
  }

  Future<void> media(String a) async {
    if (a == 'play_pause' && music != null) music = {...music!, 'playing': music!['playing'] != true};
    changed();
    await run('media_control', {'action': a});
    // Los controles de Windows tardan un instante en reflejar el cambio.
    await Future<void>.delayed(const Duration(milliseconds: 3200));
    await _live();
  }

  Future<void> focus(int minutes) async {
    await run('focus_mode', {'minutes': minutes});
    await refreshDay();
  }

  /// Suspender, reiniciar o apagar (la pantalla que llama ya ha preguntado).
  Future<String> power(String a) async {
    try {
      return '${(await s.client.q('power', {'action': a, 'confirmed': true}))['message']}';
    } catch (_) {
      return 'No se pudo hacer';
    }
  }

  @override
  void dispose() {
    _off = true;
    _t.cancel();
    _sub?.cancel();
    s.client.state.removeListener(_conn);
    Vis.on.removeListener(_seen);
    super.dispose();
  }
}

/// Hora de un evento: «18:30», «Ayer 19:11» o «24/12».
String evHour(num? ts) => ts == null ? tr('Sin hora') : hhmm(ts.toInt());

/// «Mañana, cada día»: aclara el día de lo que viene cuando no es hoy.
String nextSub(Map<String, dynamic> e) {
  final ts = e['ts'] as num?, sub = tr('${e['sub'] ?? ''}');
  if (ts == null) return sub;
  final d = DateTime.fromMillisecondsSinceEpoch(ts.toInt()), n = DateTime.now();
  final days = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  if (days == 0) return sub;
  if (days < 0) return sub.isEmpty ? tr('Se pasó la hora') : sub;
  const wd = ['El lunes', 'El martes', 'El miércoles', 'El jueves', 'El viernes', 'El sábado', 'El domingo'];
  final w = tr(days == 1 ? 'Mañana' : days < 7 ? wd[d.weekday - 1] : 'El ${d.day}/${d.month}');
  return sub.isEmpty ? w : '$w, ${sub[0].toLowerCase()}${sub.substring(1)}';
}

/// «17:48» de lo que viene (sin el día, que va en la aclaración).
String nextHour(num? ts) {
  if (ts == null) return tr('Sin hora');
  final d = DateTime.fromMillisecondsSinceEpoch(ts.toInt());
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// Reloj que se actualiza solo cada minuto.
class Clock extends StatefulWidget {
  const Clock(this.builder, {super.key});
  final Widget Function(BuildContext, String) builder;
  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  Timer? _t;
  void _arm() {
    final n = DateTime.now();
    _t = Timer(Duration(milliseconds: 60000 - n.second * 1000 - n.millisecond + 40), () {
      if (mounted) setState(() {});
      _arm();
    });
  }

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, nextHour(DateTime.now().millisecondsSinceEpoch));
}

/// Pregunta corta de energía: (título, explicación, botón).
(String, String, String) powerWords(String a) => switch (a) {
      'shutdown' => ('¿Apagar la PC?', 'Perderás lo que no hayas guardado. Tendrás 30 segundos para cancelarlo.', 'Apagar'),
      'restart' => ('¿Reiniciar la PC?', 'Perderás lo que no hayas guardado. Tendrás 30 segundos para cancelarlo.', 'Reiniciar'),
      _ => ('¿Suspender la PC?', 'Todo sigue abierto, pero el móvil no podrá usarla hasta que la enciendas.', 'Suspender'),
    };

/// Icono de un programa en el mezclador.
KIconData appIcon(String n) {
  final l = n.toLowerCase();
  if (RegExp(r'spotify|music|vlc|player|reproductor').hasMatch(l)) return KI.music;
  if (RegExp(r'discord|zoom|teams|skype|whatsapp|telegram').hasMatch(l)) return KI.mic;
  if (RegExp(r'chrome|edge|firefox|brave|opera|thorium|vivaldi|navegador').hasMatch(l)) return KI.globe;
  if (RegExp(r'sistema|system|aviso|sound').hasMatch(l)) return KI.bell;
  return KI.volume;
}

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Título de algo que viene: lo que escribió el usuario se deja tal cual; lo de Kairo se traduce.
String nextTitle(Map<String, dynamic> e) => const {'focus', 'summary', 'bedtime', 'nightOff'}.contains(e['kind']) ? tr('${e['title']}') : '${e['title']}';
