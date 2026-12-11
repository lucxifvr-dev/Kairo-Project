import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../ai/types.dart';
import '../net/bridge.dart';
import '../net/wake.dart';
import '../prefs.dart';
import 'app.dart';
import 'chat.dart';
import 'i18n.dart';
import 'icons.dart';
import 'guard.dart';
import 'kit.dart';
import 'day.dart' show askText;
import 'phone_ui.dart';
import '../notify.dart';
import '../net/arrive.dart';
import 'remote.dart';
import 'voice.dart';
import 'settings.dart';
import 'settings_extra.dart' show checkUpdate;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// ─────────────── Vinculación ───────────────

class Welcome extends StatefulWidget {
  const Welcome(this.s, {super.key, required this.onBridge});
  final Session s;
  final VoidCallback onBridge;
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  bool busy = false;
  String? err;

  Future<void> _pair(String t) async {
    setState(() {
      busy = true;
      err = null;
    });
    await widget.s.client.pair(t, name: 'Android');
    if (!mounted) return;
    setState(() {
      busy = false;
      if (!widget.s.client.paired.value) {
        err = widget.s.client.state.value == 'rechazado'
            ? 'El código no es válido o ya caducó. Genera uno nuevo en la PC.'
            : 'No se pudo conectar. Comprueba que Tailscale está activo en ambos equipos y que Kairo está abierto en la PC.';
      }
    });
  }

  bool _cam = true;

  Future<void> _manual() async {
    final v = await askText(context, 'Código de la PC', hint: 'kro-XXXX-XXXX-…', ok: 'Vincular', max: 200);
    if (v != null && v.isNotEmpty) await _pair(v);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 42, 24, 24),
          child: Column(children: [
            KText('Vincula tu PC', textAlign: TextAlign.center, style: display(context, 30)),
            const SizedBox(height: 10),
            KText('Abre Kairo en la PC y entra en Ajustes, Seguridad, Mostrar código.', textAlign: TextAlign.center, style: ts(16, c: k.mute)),
            const Spacer(),
            SizedBox(
              width: 280,
              height: 280,
              child: Stack(children: [
                const Positioned.fill(child: Glass(kind: GlassKind.bar, radius: 38)),
                if (_cam && !busy)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: MobileScanner(
                          errorBuilder: (_, __) => Center(child: Padding(padding: const EdgeInsets.all(40), child: KText('Sin permiso para la cámara: escribe el código a mano.', textAlign: TextAlign.center, style: ts(14, c: k.mute)))),
                          onDetect: (c) {
                            final v = c.barcodes.firstOrNull?.rawValue;
                            if (v != null && !busy && v.toLowerCase().startsWith('kro-')) {
                              HapticFeedback.mediumImpact();
                              _pair(v);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                if (busy) const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Corners()))),
                Positioned(left: 44, right: 44, top: 139, child: IgnorePointer(child: Container(height: 2, color: k.accent))),
              ]),
            ),
            SizedBox(height: 74, child: Center(child: Text(err ?? '', textAlign: TextAlign.center, style: ts(14, c: k.bad)))),
            const Spacer(),
            Btn('Escribir el código a mano', wide: true, height: 52, size: 16.5, onTap: busy ? null : _manual),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Btn('Qué necesito', small: true, onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => KDialog(
                      title: const KText('Para vincularlos'),
                      content: const KText('Kairo abierto en la PC, y Tailscale (gratis) en la PC y en el móvil con la misma cuenta. Tailscale crea una red privada entre los dos.'),
                      actions: [Btn('Entendido', onTap: () => Navigator.pop(ctx))],
                    ),
                  )),
              const SizedBox(width: 8),
              Btn('Es una TV box', small: true, onTap: () {
                setState(() => _cam = false);
                widget.onBridge();
              }),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Cuatro esquinas blancas para encuadrar el código.
class _Corners extends CustomPainter {
  const _Corners();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.butt;
    const m = 32.0, l = 44.0, r = 18.0;
    for (var i = 0; i < 4; i++) {
      c.save();
      c.translate(s.width / 2, s.height / 2);
      c.rotate(i * 3.14159265 / 2);
      c.translate(-s.width / 2, -s.height / 2);
      c.drawPath(
          Path()
            ..moveTo(m, m + l)
            ..lineTo(m, m + r)
            ..arcToPoint(const Offset(m + r, m), radius: const Radius.circular(r))
            ..lineTo(m + l, m),
          p);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Corners o) => false;
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.prefix});
  final String prefix;
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: KText('Escanear código', style: ts(16, w: FontWeight.w600, c: Colors.white))),
        body: Stack(children: [
          MobileScanner(
            errorBuilder: (ctx, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: KText('No se pudo usar la cámara. Revisa el permiso en los ajustes del teléfono o usa el código manual.',
                    textAlign: TextAlign.center, style: ts(14, c: Colors.white)),
              ),
            ),
            onDetect: (cap) {
              final v = cap.barcodes.isEmpty ? null : cap.barcodes.first.rawValue;
              if (!done && v != null && v.toLowerCase().startsWith(widget.prefix)) {
                done = true;
                HapticFeedback.mediumImpact();
                Navigator.of(context).pop(v);
              }
            },
          ),
          const Center(child: SizedBox(width: 280, height: 280, child: CustomPaint(painter: _Corners()))),
        ]),
      );
}

// ─────────────── Inicio ───────────────

class MobileHome extends StatefulWidget {
  const MobileHome(this.s, {super.key});
  final Session s;
  @override
  State<MobileHome> createState() => _MobileHomeState();
}

class _MobileHomeState extends State<MobileHome> with WidgetsBindingObserver {
  Session get s => widget.s;
  StreamSubscription<String>? _n;

  @override
  void initState() {
    super.initState();
    s.addListener(_rb);
    Prefs.instance.addListener(_rb);
    s.client.state.addListener(_rb);
    WidgetsBinding.instance.addObserver(this);
    _ring = s.client.rings.listen((_) => Notifier.instance.ring());
    _n = s.notices.stream.listen((t) => mounted ? toast(context, t) : null);
    // Widget de la pantalla de inicio: botones y estado.
    _wsub = HomeWidget.widgetClicked.listen(_widget, onError: (Object _) {});
    HomeWidget.initiallyLaunchedFromHomeWidget().then((u) {
      if (u != null) WidgetsBinding.instance.addPostFrameCallback((_) => _widget(u));
    }).catchError((Object _) => null);
    _pushWidget();
    // Lo que suena en la PC, para el widget de música (cada 30 s mientras la app está abierta).
    ArriveHome.instance.start(s.client); // encender la PC al llegar a casa (si está activado)
    _songT = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_pushSong());
      if (_batTick++ % 10 == 0) unawaited(_pushBattery());
    });
    // Una vez al día: ¿hay un APK nuevo en GitHub? (sin descargar nada hasta que lo pidas)
    Timer(const Duration(seconds: 20), () => unawaited(_autoUpdate()));
    // «Compartir con Kairo» desde otras apps.
    _share = ReceiveSharingIntent.instance.getMediaStream().listen(_shared, onError: (Object _) {});
    ReceiveSharingIntent.instance.getInitialMedia().then((l) {
      if (l.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _shared(l));
      ReceiveSharingIntent.instance.reset();
    });
  }

  Future<void> _autoUpdate() async {
    const st = FlutterSecureStorage();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    try {
      if (await st.read(key: 'k_upd_day') == today) return;
      await st.write(key: 'k_upd_day', value: today);
      final r = await checkUpdate(s, openNow: false);
      if (!mounted || !r.startsWith('Nueva versión')) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r),
        duration: const Duration(seconds: 12),
        action: SnackBarAction(label: 'Actualizar', onPressed: () async {
          final m = await checkUpdate(s);
          if (mounted) toast(context, m);
        }),
      ));
    } catch (_) {}
  }

  StreamSubscription<List<SharedMediaFile>>? _share;
  StreamSubscription<Uri?>? _wsub;
  String _wLast = '';

  Timer? _songT;
  StreamSubscription<void>? _ring;
  int _batTick = 0;

  /// Batería del móvil → PC (cada 5 min mientras hay conexión).
  Future<void> _pushBattery() async {
    if (!s.online) return;
    try {
      final b = await const MethodChannel('kairo/sys').invokeMapMethod<String, Object?>('battery');
      if (b != null) await s.client.call('phone_status', {'battery': b['level'], 'charging': b['charging']});
    } catch (_) {}
  }
  String _songLast = '';

  Future<void> _pushSong() async {
    var t = '';
    if (s.online) {
      try {
        final p = await s.client.q('now_playing');
        if (p['running'] == true && '${p['title'] ?? ''}'.isNotEmpty) {
          t = '${p['playing'] == true ? '♪' : '⏸'} ${p['title']}${'${p['artist'] ?? ''}'.isEmpty ? '' : ' — ${p['artist']}'}';
        }
      } catch (_) {
        return;
      }
    }
    // CPU y RAM de la PC en el widget principal (junto al estado).
    if (s.online) {
      try {
        final st = await s.client.q('sys_stats');
        final used = ((st['ram_used_mb'] as num?) ?? 0) / 1024, total = ((st['ram_total_mb'] as num?) ?? 0) / 1024;
        final line = 'PC conectada · CPU ${st['cpu_percent']} % · RAM ${used.toStringAsFixed(1)}/${total.round()} GB';
        if (line != _wLast) {
          _wLast = line;
          await HomeWidget.saveWidgetData<String>('status', line);
          await HomeWidget.updateWidget(androidName: 'KairoWidget');
        }
      } catch (_) {}
    }
    if (t == _songLast) return;
    _songLast = t;
    try {
      await HomeWidget.saveWidgetData<String>('song', t);
      await HomeWidget.updateWidget(androidName: 'KairoWidgetMedia');
    } catch (_) {}
  }

  Future<void> _pushWidget() async {
    final st = s.client.state.value;
    final t = switch (st) { 'conectado' => 'PC conectada', 'conectando' || 'reconectando' => 'Conectando…', _ => 'PC apagada o sin conexión' };
    if (t == _wLast) return;
    _wLast = t;
    try {
      await HomeWidget.saveWidgetData<String>('status', t);
      for (final w in const ['KairoWidget', 'KairoWidgetMini', 'KairoWidgetMedia']) {
        await HomeWidget.updateWidget(androidName: w);
      }
    } catch (_) {}
  }

  Future<void> _widget(Uri? u) async {
    if (u == null || !mounted) return;
    switch (u.host) {
      case 'wake':
        final ok = await s.client.wake();
        if (mounted) toast(context, ok ? 'Señal de encendido enviada' : s.client.wakeStatus.value);
      case 'panic':
        try {
          await s.client.call('panic');
          if (mounted) toast(context, 'Todo detenido en la PC');
        } catch (_) {
          if (mounted) toast(context, 'La PC no está conectada');
        }
      case 'new':
        final id = await s.newChat();
        if (id != null && mounted) _openChat(id);
      case 'panel':
        if (mounted) setState(() => tab = 1);
      case 'voice':
        if (mounted) await _push(context, CarModePage(s));
      // Mosaicos, atajos y widgets: acciones libres del catálogo (las mismas que el panel).
      case 'lock':
        await _quick('lock_screen', const {}, 'PC bloqueada');
      case 'mute':
        await _quick('set_volume', const {'percent': 0}, 'PC en silencio');
      case 'media':
        final a = u.pathSegments.isEmpty ? '' : u.pathSegments.first;
        if (const {'play_pause', 'next', 'previous'}.contains(a)) await _quick('media_control', {'action': a}, '✓');
    }
  }

  Future<void> _quick(String name, Map<String, Object?> args, String okMsg) async {
    if (!s.online) {
      // Recién abierta la app, la conexión tarda un instante.
      for (var i = 0; i < 12 && !s.online; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    if (!s.online) {
      if (mounted) toast(context, 'La PC no está conectada');
      return;
    }
    try {
      final r = await s.client.q('action_run', {'name': name, 'args': args});
      if (mounted) toast(context, r['ok'] == false ? '${r['message'] ?? 'No se pudo'}' : okMsg);
    } catch (_) {
      if (mounted) toast(context, 'No se pudo hacer en la PC');
    }
  }

  Future<void> _shared(List<SharedMediaFile> l) async {
    if (l.isEmpty || !mounted) return;
    if (!s.online) {
      toast(context, 'Conecta con la PC para usar lo compartido');
      return;
    }
    final texts = [for (final x in l) if (x.type == SharedMediaType.text || x.type == SharedMediaType.url) x.path];
    final files = [for (final x in l) if (x.type != SharedMediaType.text && x.type != SharedMediaType.url) x.path];
    if (files.isNotEmpty) {
      if (!await confirmDialog(context, 'Enviar a la PC', '${files.length} archivo(s) se guardarán en Descargas\\Kairo de la PC.', ok: 'Enviar')) return;
      var ok = 0;
      for (final f in files) {
        if (await uploadPath(s, f)) ok++;
      }
      if (mounted) toast(context, '$ok de ${files.length} archivo(s) enviados');
      return;
    }
    final t = texts.join('\n').trim();
    if (t.isEmpty) return;
    final k = K.of(context);
    final url = RegExp(r'https?://\S+').firstMatch(t)?.group(0);
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: k.s1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 6), child: KText('Compartido con Kairo', style: display(ctx, 18))),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text(t, maxLines: 3, overflow: TextOverflow.ellipsis, style: dim(ctx, 13))),
          if (url != null) SettingRow('Abrir en la PC', icon: KI.globe, onTap: () => Navigator.pop(ctx, 'open')),
          if (url != null) SettingRow('Descargar en la PC', sub: 'Se guarda en Descargas/Kairo; no se abre solo', icon: KI.download, onTap: () => Navigator.pop(ctx, 'download')),
          SettingRow('Copiar en la PC', icon: KI.clip, onTap: () => Navigator.pop(ctx, 'copy')),
          SettingRow('Guardar como nota', icon: KI.note, onTap: () => Navigator.pop(ctx, 'note')),
          SettingRow('Preguntar a Kairo', icon: KI.sparkle, onTap: () => Navigator.pop(ctx, 'ask')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    try {
      switch (pick) {
        case 'open':
          // Directo, sin pasar por la IA (no gasta tokens).
          await _quick('open_url', {'url': url}, 'Abierto en la PC');
        case 'download':
          await s.client.q('download_url', {'url': url});
          if (mounted) toast(context, 'Descargando en la PC… te aviso al terminar');
        case 'copy':
          await s.client.call('clip_set', {'text': t});
          if (mounted) toast(context, 'Copiado en la PC');
        case 'note':
          await s.client.call('note_add', {'text': t.length > 1000 ? t.substring(0, 1000) : t});
          if (mounted) toast(context, 'Nota guardada');
        case 'ask':
          final id = await s.newChat();
          if (id != null && mounted) await _push(context, MobileChatPage(s, id, autoSend: 'Te comparto esto desde el móvil, explícamelo o resúmelo: $t'));
      }
    } catch (_) {
      if (mounted) toast(context, 'No se pudo completar');
    }
  }

  @override
  void dispose() {
    s.removeListener(_rb);
    Prefs.instance.removeListener(_rb);
    s.client.state.removeListener(_rb);
    WidgetsBinding.instance.removeObserver(this);
    _n?.cancel();
    _songT?.cancel();
    _ring?.cancel();
    _share?.cancel();
    _wsub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    // Al volver a la app, reconecta enseguida si se había perdido la conexión.
    if (st == AppLifecycleState.resumed && !s.online && s.client.state.value != 'conectando') s.client.connect();
  }

  void _rb() {
    if (mounted) setState(() {});
    _pushWidget();
    final pa = s.pendingApprove;
    if (pa != null && mounted) {
      s.pendingApprove = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _approve(pa.id, pa.summary));
    }
  }

  /// Aprobación pedida desde la notificación: se confirma aquí (con huella si está activada).
  Future<void> _approve(String id, String summary) async {
    final live = ChatController.live.where((c) => '${c.confirm?['id']}' == id).firstOrNull;
    if (!await askSheet(context, title: summary.isEmpty ? '¿Permitir la acción pendiente?' : summary, text: 'Te lo pide Kairo en la PC', yes: Guard.instance.confirmAuth ? 'Permitir con la huella' : 'Permitir', no: 'No permitir')) {
      live != null ? live.answerConfirm(false) : s.client.confirmReply(id, false);
      return;
    }
    if (!mounted || !await Guard.instance.verify(context, 'Aprobar: $summary')) return;
    live != null ? live.answerConfirm(true) : s.client.confirmReply(id, true);
    if (mounted) toast(context, 'Acción permitida');
  }

  void _openChat(String id) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MobileChatPage(s, id)));

  int tab = 0;

  Future<void> _tab(int i) async {
    // Ver la pantalla de la PC pide huella.
    if (i == 2) {
      if (!s.online) return toast(context, 'Enciende la PC para ver su pantalla');
      if (!await Guard.instance.verify(context, 'Ver y usar la pantalla de la PC', force: true)) return;
    }
    if (mounted) setState(() => tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final on = s.online;
    final page = switch (tab) {
      1 when on => PhoneControls(s),
      2 when on => RemoteScreen(s),
      3 => PhoneMore(s),
      _ => on ? PhoneDay(s) : PhoneOff(s),
    };
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (did, _) => did ? null : setState(() => tab = 0),
      child: Scaffold(
        resizeToAvoidBottomInset: tab != 2,
        body: Stack(children: [
          Positioned.fill(child: KSwitch(id: '$tab$on', align: Alignment.center, child: page)),
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(left: 20, right: 20, bottom: 14 + MediaQuery.paddingOf(context).bottom, child: PhoneTabs(tab, _tab)),
        ]),
      ),
    );
  }
}

Future<void> _push(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

// ─────────────── Chat ───────────────

class MobileChatPage extends StatefulWidget {
  const MobileChatPage(this.s, this.id, {super.key, this.autoSend});
  final Session s;
  final String id;
  final String? autoSend;
  @override
  State<MobileChatPage> createState() => _MobileChatPageState();
}

class _MobileChatPageState extends State<MobileChatPage> {
  late final ChatController ctl = ChatController(widget.s.client, widget.id, onChanged: widget.s.refresh)
    ..load().then((_) {
      final t = widget.autoSend;
      if (t != null && mounted) ctl.send(t);
    });

  @override
  void initState() {
    super.initState();
    ctl.addListener(_rb);
    widget.s.client.state.addListener(_rb);
  }

  @override
  void dispose() {
    ctl.removeListener(_rb);
    widget.s.client.state.removeListener(_rb);
    ctl.dispose();
    super.dispose();
  }

  void _rb() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final on = widget.s.online, p = ctl.confirm;
    final items = p == null ? const <Map>[] : [for (final x in (p['items'] as List? ?? const [])) x as Map];
    return Scaffold(
      body: Stack(children: [
        SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
              child: Row(children: [
                IconB(KI.arrowBack, tip: 'Volver', size: 40, iconSize: 20, fill: true, onTap: () => Navigator.pop(context)),
                const SizedBox(width: 14),
                Expanded(child: Text(tr(!on ? tr('Sin conexión con la PC') : ctl.busy ? tr('Trabajando en tu PC') : ''), style: ts(14, c: k.mute))),
              ]),
            ),
            Expanded(child: ChatView(ctl, enabled: on)),
          ]),
        ),
        if (p != null) ...[
          const Positioned.fill(child: ColoredBox(color: Color(0x8C020408))),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Appear(
              dy: 60,
              child: Builder(builder: (context) {
                final (yes, no, hint) = confirmWords(p);
                final f = Guard.instance.confirmAuth;
                return AskSheet(
                  title: '${p['summary']}',
                  text: hint,
                  yes: f ? '$yes con la huella' : yes,
                  no: no,
                  finger: f,
                  extra: items.isEmpty
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Text(tr([for (final x in items) '${x['name']}', if (((p['more'] as num?) ?? 0) > 0) 'y ${p['more']} más'].join('\n')), textAlign: TextAlign.center, maxLines: 7, overflow: TextOverflow.ellipsis, style: ts(14.5, c: k.ink2, h: 1.6)),
                        ),
                  onNo: () => ctl.answerConfirm(false),
                  onYes: () async {
                    if (await Guard.instance.verify(context, 'Aprobar: ${p['summary']}')) ctl.answerConfirm(true);
                  },
                );
              }),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Preguntas con la PC apagada: usa directamente las IAs gratuitas (copia de la configuración del PC).
class OfflineChatPage extends StatefulWidget {
  const OfflineChatPage(this.s, {super.key});
  final Session s;
  @override
  State<OfflineChatPage> createState() => _OfflineChatPageState();
}

class _OfflineChatPageState extends State<OfflineChatPage> {
  static const _sys = 'Eres Kairo, asistente de IA en el móvil del usuario. La PC está apagada o sin conexión, así que ahora no puedes '
      'ejecutar acciones en ella. Responde en español, breve y directo. Si el usuario quiere que la PC haga algo, dile que escriba '
      '«enciende la PC y luego …»: la tarea quedará en cola y se enviará al conectar.';
  final ctl = TextEditingController();
  final scroll = ScrollController();
  final msgs = <NMsg>[];
  String live = '', provider = '';
  String? err;
  bool busy = false;

  @override
  void dispose() {
    ctl.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final t = ctl.text.trim();
    if (t.isEmpty || busy) return;
    ctl.clear();
    final c = widget.s.client;
    final w = parseWake(t);
    if (w.wake) {
      if (w.task.isNotEmpty) await c.queueAdd(w.task);
      final ok = await c.wake();
      setState(() => msgs
        ..add(NMsg.user(t))
        ..add(NMsg.assistant(ok
            ? 'Envío la señal de encendido a la PC.${w.task.isEmpty ? '' : ' Cuando conecte le mandaré: «${w.task}».'}'
            : c.wakeStatus.value)));
      _down();
      return;
    }
    setState(() {
      msgs.add(NMsg.user(t));
      busy = true;
      err = null;
      live = '';
    });
    _down();
    final buf = StringBuffer();
    try {
      final ctx = msgs.length > 12 ? msgs.sublist(msgs.length - 12) : [...msgs];
      while (ctx.isNotEmpty && ctx.first.role != 'user') {
        ctx.removeAt(0);
      }
      await for (final e in widget.s.phoneChain.round(ctx, system: _sys, tools: null)) {
        switch (e) {
          case AiText x:
            buf.write(x.text);
            if (mounted) setState(() => live = buf.toString());
            _down();
          case AiUsed u:
            provider = u.name;
            buf.clear();
          case AiReset _:
            buf.clear();
          default:
            break;
        }
      }
      if (buf.isNotEmpty) msgs.add(NMsg.assistant(buf.toString()));
    } on AiError catch (e) {
      err = e.friendly;
    } catch (e) {
      err = 'No hay ninguna IA disponible. Conéctate una vez con la PC encendida para copiar la configuración.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        live = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget line(String t, bool me) => Padding(
          padding: EdgeInsets.only(top: me ? 22 : 0, bottom: 12),
          child: me ? Text(t, style: t.length < 120 ? display(context, 26) : ts(17, w: FontWeight.w600, c: k.fg)) : RichBody(t, color: k.fg, size: 16.5),
        );
    return phonePage(
      context,
      'Preguntar a la IA',
      scroll: false,
      Column(children: [
        Expanded(
          child: msgs.isEmpty && !busy
              ? const Empty(KI.chat, 'Con la PC apagada solo puedo responder', sub: 'Escribe «enciende la PC y luego…» y se lo dejo dicho')
              : ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(24, 0, 24, 16), children: [
                  for (final m in msgs) line(m.text, m.role == 'user'),
                  if (live.isNotEmpty) line('$live ▍', false),
                  if (busy && live.isEmpty) KText('Pensando', style: ts(15, c: k.mute)),
                  if (err != null) Text(err!, style: ts(14.5, c: k.bad)),
                  if (!busy && provider.isNotEmpty && msgs.isNotEmpty) Text(provider, style: ts(12, c: k.mute)),
                ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 14 + MediaQuery.paddingOf(context).bottom),
          child: Composer(controller: ctl, height: 60, busy: busy, hint: 'Pregunta algo', onSend: (t) {
            ctl.text = t;
            _send();
          }),
        ),
      ]),
    );
  }
}

// ─────────────── Modo puente (TV box) ───────────────

class BridgePage extends StatelessWidget {
  const BridgePage({super.key, required this.onExit});
  final Future<void> Function() onExit;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final b = BridgeServer.instance;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Row(children: [
            const KLogo(40, tile: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                KText('Modo puente', style: display(context, 24)),
                ValueListenableBuilder<bool>(
                  valueListenable: b.running,
                  builder: (_, on, __) => Row(children: [
                    Dot(on ? k.accent : k.bad),
                    const SizedBox(width: 8),
                    Text(tr(on ? 'Esperando para encender la PC' : 'Parado. ¿Está abierto Tailscale?'), style: dim(context, 13)),
                  ]),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 22),
          ValueListenableBuilder<String>(
            valueListenable: b.code,
            builder: (_, code, __) => code.isEmpty
                ? Btn('Reintentar', icon: KI.refresh, kind: BtnKind.primary, onTap: () async {
                    final e = await b.start();
                    if (e != null && context.mounted) toast(context, e);
                  })
                : Panel(
                    child: Column(children: [
                      KText('Escanea este código desde el móvil:\nAjustes, Encender la PC, Escanear', textAlign: TextAlign.center, style: dim(context, 13)),
                      const SizedBox(height: 14),
                      Container(color: Colors.white, padding: const EdgeInsets.all(10), child: QrImageView(data: code, size: 210)),
                      const SizedBox(height: 10),
                      KText('Es una clave secreta: no la compartas.', style: mono(context, 11, col: k.amber)),
                    ]),
                  ),
          ),
          const SizedBox(height: 18),
          Section('Requisitos para que funcione', [
            const SettingRow('Tailscale abierto con la misma cuenta', icon: KI.network),
            const SettingRow('Conectada a la red de casa (mejor por cable)', icon: KI.cable),
            const SettingRow('Sin ahorro de energía para Kairo y Tailscale', sub: 'Ajustes de Android › Batería › Sin restricciones', icon: KI.battery),
          ]),
          Section('Actividad', [
            ValueListenableBuilder<List<String>>(
              valueListenable: b.log,
              builder: (_, l, __) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(tr(l.isEmpty ? 'Sin actividad' : l.reversed.take(12).join('\n')), style: mono(context, 11)),
              ),
            ),
          ]),
          Row(children: [
            Expanded(child: Btn('Cambiar clave', icon: KI.key, onTap: () async {
              if (await confirmDialog(context, 'Cambiar clave del puente', 'Los móviles que usan este puente tendrán que escanear el código nuevo.')) {
                await b.rotate();
              }
            })),
            const SizedBox(width: 10),
            Expanded(child: Btn('Salir del modo puente', kind: BtnKind.danger, onTap: onExit)),
          ]),
        ]),
      ),
    );
  }
}


