import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_paths.dart' show safeMode;
import '../net/host.dart' show hostHealth;
import '../notify.dart';
import '../prefs.dart';
import 'annotate.dart';
import 'app.dart';
import 'chat.dart';
import 'controls.dart';
import 'day.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'mini.dart';
import 'onboarding.dart';
import 'palette.dart';
import 'pc.dart';
import 'rules_ui.dart';
import 'settings.dart';
import 'titlebar.dart';
import 'tray.dart';

/// Ventana de la PC: barra superior con Día, Controles, Reglas y Ajustes.
class DesktopShell extends StatefulWidget {
  const DesktopShell(this.s, {super.key});
  final Session s;
  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

const _tabs = ['Inicio', 'Controles', 'Reglas', 'Ajustes'];

class _DesktopShellState extends State<DesktopShell> {
  Session get s => widget.s;
  int tab = 0;
  String sec = 'General';
  ChatController? chat;
  StreamSubscription<String>? _n;
  bool onboard = false, _paletteOpen = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_keys);
    s.addListener(_rebuild);
    Prefs.instance.addListener(_rebuild); // al cambiar de idioma se redibuja todo
    _n = s.notices.stream.listen((t) => mounted ? toast(context, t) : null);
    s.pc;
    _checkOnboard();
    KTray.instance.hiddenOnce.addListener(_trayHint);
  }

  /// Primer arranque: guía de bienvenida (se guarda en la PC que ya se vio).
  Future<void> _checkOnboard() async {
    for (var i = 0; i < 20 && !s.online; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    try {
      final st = await s.client.q('settings_get');
      if (st['onboarded'] != true && mounted) setState(() => onboard = true);
    } catch (_) {}
  }

  void _trayHint() {
    if (KTray.instance.hiddenOnce.value) Notifier.instance.show('Kairo sigue activo', 'Está en la bandeja del sistema para que el móvil funcione.');
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keys);
    KTray.instance.hiddenOnce.removeListener(_trayHint);
    s.removeListener(_rebuild);
    Prefs.instance.removeListener(_rebuild);
    _n?.cancel();
    chat?.dispose();
    super.dispose();
  }

  void _rebuild() {
    // El chat abierto se borró desde otro dispositivo: se cierra en vez de quedar vacío.
    final c = chat;
    if (c != null && !c.busy && s.listLoaded && !s.listLoading && !s.all.any((x) => x['id'] == c.id)) {
      chat = null;
      s.currentId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
    }
    if (mounted) setState(() {});
  }

  void _open(String? id) {
    final old = chat;
    chat = id == null ? null : (ChatController(s.client, id, onChanged: () {
      s.refresh();
      s.pc.refreshDay();
    })..load());
    s.currentId = id;
    setState(() => tab = 0);
    // Se suelta cuando ya no se ve (la conversación se desvanece).
    if (old != null) Future<void>.delayed(const Duration(milliseconds: 700), old.dispose);
    if (id == null) s.pc.refreshDay();
  }

  /// Lo que se escribe en la cápsula: sigue la conversación abierta o empieza una nueva.
  Future<void> _ask(String t) async {
    if (chat != null && tab == 0) return chat!.send(t);
    final id = await s.newChat();
    if (id == null) return;
    _open(id);
    final c = chat!;
    await c.load();
    c.send(t);
  }

  void _goto(int t, [String? section]) => setState(() {
        tab = t;
        if (section != null) sec = section;
      });

  Future<void> _new({bool incognito = false}) async {
    final id = await s.newChat(incognito: incognito);
    if (id != null) _open(id);
  }

  /// Atajos de la ventana, funcionen donde esté el foco: Ctrl+K buscador, Ctrl+N conversación nueva, Esc vuelve al día.
  bool _keys(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? true) || Guard.instance.locked) return false;
    if (e.logicalKey == LogicalKeyboardKey.escape && tab == 0 && chat != null && !chat!.busy) {
      _open(null);
      return true;
    }
    if (!HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed) return false;
    if (e.logicalKey == LogicalKeyboardKey.keyK) {
      _palette();
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyN) {
      _new();
      return true;
    }
    return false;
  }

  Future<void> _palette() async {
    if (_paletteOpen) return;
    _paletteOpen = true;
    final pc = s.pc;
    Future<void> act(String name, [Map<String, Object?> args = const {}]) async {
      final r = await pc.run(name, args);
      if (mounted && r != null) toast(context, '${r['message']}');
      await pc.refreshDay();
    }

    const st = 'Ajustes';
    final focus = Cmd(pc.focusLeft > 0 ? 'Quitar la concentración' : 'Concentración, 25 minutos', KI.eye, () => act('focus_mode', {'minutes': pc.focusLeft > 0 ? 0 : 25}), sub: 'Modo', keys: 'foco estudiar');
    final fresh = Cmd('Conversación nueva', KI.compose, _new, sub: 'Ctrl N', keys: 'chat');
    final mini = Cmd('Modo mini', KI.frame, MiniMode.instance.enter, sub: 'Ventana pequeña', keys: 'flotante');
    final shot = Cmd('Captura de pantalla para dibujar encima', KI.image, () => openAnnotate(context, s), keys: 'anotada');
    final cmds = <Cmd>[
      focus,
      for (final r in pc.recipes) Cmd('${r['name']}', KI.checklist, () => runMode(context, s, '${r['name']}'), sub: 'Modo'),
      for (final e in pc.next) Cmd('${e['title']}', e['kind'] == 'task' ? KI.check : KI.clock, () => _open(null), sub: e['ts'] == null ? 'Sin hora' : '${nextHour(e['ts'] as num?)}${nextSub({...e, 'sub': ''}).isEmpty ? ', hoy' : ', ${nextSub({...e, 'sub': ''}).toLowerCase()}'}'),
      fresh,
      Cmd('Conversación privada', KI.incognito, () => _new(incognito: true), sub: 'No se guarda', keys: 'incognito'),
      mini,
      shot,
      Cmd('Bloquear la PC', KI.lock, () => act('lock_screen'), sub: 'Energía'),
      for (final (a, t, i) in const [('sleep', 'Suspender la PC', KI.moon), ('restart', 'Reiniciar la PC', KI.refresh), ('shutdown', 'Apagar la PC', KI.power)])
        Cmd(t, i, () => askPower(context, s, a), sub: 'Energía'),
      Cmd('Pausar o seguir con la música', KI.playCircle, () => pc.media('play_pause'), sub: 'Música', keys: 'spotify cancion reproducir'),
      Cmd('Siguiente canción', KI.music, () => pc.media('next'), sub: 'Música'),
      Cmd('Silenciar', KI.volume, () => pc.setVol(0, send: true), sub: 'Sonido', keys: 'mute volumen'),
      Cmd('Volumen al 50 %', KI.volume, () => pc.setVol(50, send: true), sub: 'Sonido'),
      Cmd('Detener todo', KI.halt, () async => s.host?.panic(), keys: 'panico parar', sub: 'Al momento'),
      Cmd('Ver conversaciones archivadas', KI.archive, _archived, sub: 'Conversaciones'),
      if (Guard.instance.hasPin) Cmd('Bloquear Kairo', KI.lock, Guard.instance.lock),
      for (final x in settingsIndex) Cmd(x.$1, KI.sliders, () => _goto(3, x.$2), sub: st, keys: x.$2),
      for (final t in const ['Controles', 'Reglas']) Cmd(t, KI.sliders, () => _goto(_tabs.indexOf(t)), sub: 'Pantalla'),
    ];
    final ideas = ([...chatIdeas]..shuffle()).take(3);
    await showPalette(context, cmds, _ask,
        start: [focus, fresh, mini, shot, for (final i in ideas) Cmd(i.$1, i.$2, () => _ask(i.$1), sub: 'Prueba a pedirlo')],
        more: (q) async {
          try {
            final r = await s.client.chatSearch(q);
            return [for (final x in r.take(5)) Cmd('${x['title']}', KI.chat, () => _open('${x['chatId']}'), sub: hhmm((s.all.where((c) => c['id'] == x['chatId']).firstOrNull?['updated']) as int?))];
          } catch (_) {
            return const [];
          }
        });
    _paletteOpen = false;
  }

  Future<void> _archived() async {
    final l = s.all.where((c) => c['archived'] == true).toList();
    if (l.isEmpty) return toast(context, 'No hay conversaciones archivadas');
    _paletteOpen = false;
    await showPalette(context, [for (final c in l) Cmd('${c['title']}', KI.archive, () => _open('${c['id']}'), sub: hhmm(c['updated'] as int?))], _ask);
  }

  @override
  Widget build(BuildContext context) {
    if (onboard) {
      return Scaffold(
        body: Onboarding(s,
            onDone: () => setState(() => onboard = false),
            onOpenAis: () => setState(() {
                  onboard = false;
                  tab = 3;
                  sec = 'IAs';
                })),
      );
    }
    final page = switch (tab) {
      0 => DayPage(s, chat: chat, onOpen: _open, onAsk: _ask, onControls: () => _goto(1), onCity: () => _goto(3, 'Cómo te habla')),
      1 => ControlsPage(s),
      2 => RulesPage(s),
      _ => SettingsScreen(s, section: sec, onSection: (v) => setState(() => sec = v), onIncognito: () => _new(incognito: true), onGuide: () => setState(() => onboard = true)),
    };
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: motionOn ? const Duration(milliseconds: 240) : Duration.zero,
            layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, if (cur != null) cur]),
            child: KeyedSubtree(key: ValueKey(tab), child: page),
          ),
        ),
        Positioned(left: 0, right: 0, top: 0, height: 60, child: _bar(context)),
        if (safeMode)
          Positioned(
            left: 0,
            right: 0,
            top: 62,
            child: Center(
              child: Glass(
                kind: GlassKind.bar,
                radius: 18,
                pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: KText('Modo seguro: Kairo falló al arrancar varias veces y se abrió sin música, reglas ni vigilancia. Al reiniciar volverá a la normalidad.', style: ts(13, c: K.of(context).fg)),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _bar(BuildContext context) {
    final k = K.of(context);
    return KTitleBar(
      child: Row(children: [
        SizedBox(
          width: 360,
          child: tab == 3
              ? null
              : Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: Row(children: [const KLogo(24), const SizedBox(width: 9), Text(tr('Kairo'), style: ts(15, w: FontWeight.w600, c: k.fg))]),
                ),
        ),
        Expanded(
          child: Center(
            child: Seg<int>([for (final (i, t) in _tabs.indexed) (i, t)], tab, (i) {
              // Pulsar «Día» estando en una conversación vuelve al día.
              if (i == 0 && tab == 0 && chat != null && !chat!.busy) return _open(null);
              _goto(i);
            }, tabs: true),
          ),
        ),
        SizedBox(
          width: 360,
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            IconB(KI.search, tip: 'Buscar (Ctrl K)', fill: true, onTap: _palette),
            const SizedBox(width: 8),
            ValueListenableBuilder<Map<String, Object?>>(
              valueListenable: hostHealth,
              builder: (_, h, __) {
                final n = ((h['phones'] as List?) ?? const []).length;
                return IconB(KI.phone,
                    tip: n == 0 ? 'Ningún móvil conectado' : n == 1 ? 'Móvil conectado' : '$n móviles conectados', fill: true, color: n > 0 ? k.accent : null, onTap: () => _goto(3, 'Seguridad'));
              },
            ),
            SizedBox(width: Platform.isWindows ? 16 : 24),
            if (Platform.isWindows) const KCaption(),
          ]),
        ),
      ]),
    );
  }
}

/// Ejecuta un modo (receta) y avisa del resultado.
Future<void> runMode(BuildContext context, Session s, String name) async {
  try {
    final x = await s.client.q('recipe_run', {'name': name});
    if (context.mounted) toast(context, '${x['text']}');
    await s.refresh();
    await s.pc.refreshDay();
  } catch (_) {
    if (context.mounted) toast(context, 'No se pudo poner el modo');
  }
}

/// Pregunta antes de suspender, reiniciar o apagar.
Future<void> askPower(BuildContext context, Session s, String a) async {
  final (t, d, ok) = powerWords(a);
  if (!await confirmDialog(context, t, d, ok: ok)) return;
  final m = await s.pc.power(a);
  if (!context.mounted) return;
  if (a == 'sleep') return toast(context, m);
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(m),
    duration: const Duration(seconds: 28),
    action: SnackBarAction(label: tr('Cancelar'), onPressed: () async {
      final r = await s.pc.run('cancel_shutdown');
      if (context.mounted && r != null) toast(context, '${r['message']}');
    }),
  ));
}

/// Detalle del comprobador: Tailscale, móviles vinculados y móviles de la red Tailscale.
class HealthDialog extends StatelessWidget {
  const HealthDialog(this.h, {super.key});
  final Map<String, Object?> h;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget row(KIconData i, bool ok, String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            KTile(i, size: 32, iconSize: 18, radius: 9),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a, style: ts(14.5, w: FontWeight.w500, c: k.fg)),
                if (b.isNotEmpty) Text(b, style: ts(13, c: k.mute)),
              ]),
            ),
            const SizedBox(width: 12),
            KIcon(ok ? KI.check : KI.minus, size: 18, color: ok ? k.accent : k.mute),
          ]),
        );
    String name(Object? n) => '$n' == 'Android' ? 'Tu móvil' : '$n';
    final paired = ((h['paired'] as List?) ?? const []).cast<Map>();
    final net = ((h['tsPhones'] as List?) ?? const []).cast<Map>();
    final ok = h['ts'] == 'ok';
    return KDialog(
      icon: KI.network,
      title: const KText('Estado de la conexión'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KList(title: 'Esta PC', [
              row(KI.network, ok, ok ? 'Tailscale funciona' : '${h['tsText'] ?? 'Comprobando'}', '${h['ip'] ?? ''}'),
              row(KI.desktop, h['bound'] == true, 'Kairo', h['bound'] == true ? 'Acepta a tus móviles' : 'Solo escucha en esta PC'),
            ]),
            const SizedBox(height: 18),
            KList(title: 'Móviles vinculados', [
              if (paired.isEmpty) const SettingRow('Ninguno todavía', sub: 'Vincula uno en Ajustes, Seguridad'),
              for (final p in paired)
                row(KI.phone, p['connected'] == true, name(p['name']), '${p['connected'] == true ? 'Conectado' : 'Última vez ${p['seen']}'}${p['battery'] == null ? '' : ', batería ${p['battery']}'}'),
            ]),
            const SizedBox(height: 18),
            KList(title: 'En tu red de Tailscale', [
              if (net.isEmpty) SettingRow('Ningún móvil', sub: ok ? 'Instala Tailscale en el móvil con la misma cuenta' : 'Hace falta Tailscale'),
              for (final p in net) row(KI.phone, p['online'] == true, '${p['name']}', '${p['seen']}'),
            ]),
            if (net.isNotEmpty && net.every((p) => p['online'] != true))
              Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: KText('Abre Tailscale en el móvil y pulsa Connect. Quítale también el ahorro de batería.', style: ts(13, c: k.mute))),
          ]),
        ),
      ),
      actions: [
        if (((h['phones'] as List?) ?? const []).isNotEmpty)
          Btn('Hacer sonar el móvil', icon: KI.bell, onTap: () async {
            try {
              final r = await MiniMode.instance.session!.client.q('find_phone');
              if (context.mounted) toast(context, r['rang'] == 1 ? 'Tu móvil está sonando' : 'Suenan ${r['rang']} móviles');
            } catch (_) {}
          }),
      ],
    );
  }
}

/// Registro de lo que hace Kairo: cada acción (con «Repetir») y los mensajes internos.
class LogPanel extends StatefulWidget {
  const LogPanel(this.s, {super.key});
  final Session s;
  @override
  State<LogPanel> createState() => _LogPanelState();
}

class _LogPanelState extends State<LogPanel> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final h = widget.s.host!;
    return KDialog(
      icon: KI.log,
      title: const KText('Lo que ha hecho Kairo'),
      content: SizedBox(
        width: 600,
        height: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Seg<int>(const [(0, 'Acciones'), (1, 'Sistema')], tab, (i) => setState(() => tab = i)),
          const SizedBox(height: 10),
          Expanded(
            child: tab == 0
                ? ValueListenableBuilder<List<Map<String, Object?>>>(
                    valueListenable: h.actionLog.recent,
                    builder: (_, l, __) => l.isEmpty
                        ? const Empty(KI.log, 'Todavía nada', sub: 'Aquí sale todo lo que Kairo haga en la PC')
                        : ListView(children: [for (final e in l.reversed.take(80)) _entry(context, k, e)]),
                  )
                : ValueListenableBuilder<List<String>>(
                    valueListenable: h.logs,
                    builder: (_, l, __) => ListView(reverse: true, children: [for (final x in l.reversed) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(x, style: code(context, 12, col: k.ink2)))]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _entry(BuildContext context, K k, Map<String, Object?> e) {
    final ok = e['ok'] == true, dec = '${e['decision']}';
    final no = const {'rejected', 'timeout', 'cancelled'}.contains(dec), bad = dec == 'blocked' || dec == 'limit' || (!ok && !no);
    final how = switch (dec) {
      'approved' => 'Diste permiso',
      'rejected' => 'Dijiste que no',
      'timeout' => 'Nadie respondió',
      'cancelled' => 'Se canceló',
      'blocked' => 'Bloqueada',
      'limit' => 'Demasiadas seguidas',
      _ => 'Sin preguntar',
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: KIcon(bad ? KI.close : (no ? KI.block : KI.check), size: 17, color: bad ? k.bad : (no ? k.amber : k.accent))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['message']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(14.5, c: k.fg)),
            Text('$how${'${e['device']}'.isEmpty ? '' : ', desde ${e['device']}'}', style: ts(13, c: k.mute)),
          ]),
        ),
        const SizedBox(width: 12),
        // Repetir: solo acciones que se ejecutaron bien y guardaron sus parámetros.
        if (e['raw'] is Map && ok)
          IconB(KI.refresh, tip: 'Repetir', size: 26, iconSize: 16, color: k.mute, onTap: () async {
            try {
              final r = await widget.s.client.q('log_repeat', {'ts': e['ts']});
              if (context.mounted) toast(context, '${r['message']}');
            } catch (_) {
              if (context.mounted) toast(context, 'No se puede repetir esta acción');
            }
          }),
        const SizedBox(width: 8),
        Text(hhmm(e['ts'] as int?), style: ts(13, c: k.mute)),
      ]),
    );
  }
}
