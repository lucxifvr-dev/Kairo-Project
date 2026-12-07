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
import 'app.dart';
import 'chat.dart';
import 'chatmenu.dart';
import 'i18n.dart';
import 'icons.dart';
import 'guard.dart';
import 'kit.dart';
import 'panel.dart';
import 'remote.dart';
import 'voice.dart';
import 'settings.dart';

// ─────────────── Vinculación ───────────────

class Welcome extends StatefulWidget {
  const Welcome(this.s, {super.key, required this.onBridge});
  final Session s;
  final VoidCallback onBridge;
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final tok = TextEditingController();
  bool busy = false;
  String? err;

  @override
  void dispose() {
    tok.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(22, 36, 22, 22), children: [
          const Align(alignment: Alignment.centerLeft, child: KLogo(52, tile: true)),
          const SizedBox(height: 26),
          KText('// vincular dispositivo', style: mono(context, 12, col: k.accent)),
          const SizedBox(height: 8),
          KText('Conecta tu móvil\ncon tu PC.', style: display(context, 34)),
          const SizedBox(height: 12),
          KText('En la PC abre Kairo › Ajustes › Seguridad › «Nuevo código». El código dura 5 minutos y sirve una sola vez.',
              style: dim(context, 14)),
          const SizedBox(height: 24),
          Btn('Escanear código QR', icon: KI.scan, kind: BtnKind.primary, wide: true, busy: busy, onTap: () async {
            final v = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScanPage(prefix: 'kro-')));
            if (v != null) await _pair(v);
          }),
          const SizedBox(height: 18),
          Row(children: [Expanded(child: Divider(color: k.line)), Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: KText('o', style: dim(context, 12))), Expanded(child: Divider(color: k.line))]),
          const SizedBox(height: 18),
          TextField(
            controller: tok,
            style: mono(context, 13, col: k.fg),
            decoration: InputDecoration(hintText: tr('kro-XXXX-XXXX-…'), labelText: tr('Código manual')),
          ),
          const SizedBox(height: 10),
          Btn('Vincular con código', kind: BtnKind.soft, wide: true, busy: busy, onTap: () {
            if (tok.text.trim().isNotEmpty) _pair(tok.text);
          }),
          if (err != null) ...[
            const SizedBox(height: 14),
            Panel(color: k.accentSoft, border: k.accent.withValues(alpha: .4), pad: const EdgeInsets.all(12), child: Text(err!, style: body(context, 13))),
          ],
          const SizedBox(height: 28),
          Section('Requisitos', [
            SettingRow('Tailscale en ambos equipos', sub: 'Gratis. Misma cuenta en la PC y el móvil: crea una red privada cifrada entre ellos.', icon: KI.network),
            SettingRow('Kairo abierto en la PC', sub: 'La PC es el anfitrión: ejecuta las acciones y guarda la memoria.', icon: KI.desktop),
          ]),
          Section('Otro uso', [
            SettingRow('Usar este dispositivo como puente',
                sub: 'Para una TV box Android que se queda en casa: enciende la PC cuando estás fuera.',
                icon: KI.router,
                trailing: KIcon(KI.chevronRight, color: k.mute),
                onTap: widget.onBridge),
          ]),
          const SizedBox(height: 12),
          const Center(child: Signature()),
          const SizedBox(height: 6),
          Center(child: Text(copyright, style: mono(context, 9, col: k.mute))),
        ]),
      ),
    );
  }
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
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE5243B), width: 2.5), borderRadius: BorderRadius.circular(22)),
            ),
          ),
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
  String q = '';
  List<Map<String, dynamic>>? results;
  Timer? _qt;
  StreamSubscription<String>? _n;

  @override
  void initState() {
    super.initState();
    s.addListener(_rb);
    s.client.state.addListener(_rb);
    WidgetsBinding.instance.addObserver(this);
    _n = s.notices.stream.listen((t) => mounted ? toast(context, t) : null);
    // Widget de la pantalla de inicio: botones y estado.
    _wsub = HomeWidget.widgetClicked.listen(_widget, onError: (Object _) {});
    HomeWidget.initiallyLaunchedFromHomeWidget().then((u) {
      if (u != null) WidgetsBinding.instance.addPostFrameCallback((_) => _widget(u));
    }).catchError((Object _) => null);
    _pushWidget();
    // «Compartir con Kairo» desde otras apps.
    _share = ReceiveSharingIntent.instance.getMediaStream().listen(_shared, onError: (Object _) {});
    ReceiveSharingIntent.instance.getInitialMedia().then((l) {
      if (l.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _shared(l));
      ReceiveSharingIntent.instance.reset();
    });
  }

  StreamSubscription<List<SharedMediaFile>>? _share;
  StreamSubscription<Uri?>? _wsub;
  String _wLast = '';

  Future<void> _pushWidget() async {
    final st = s.client.state.value;
    final t = switch (st) { 'conectado' => 'PC conectada', 'conectando' || 'reconectando' => 'Conectando…', _ => 'PC apagada o sin conexión' };
    if (t == _wLast) return;
    _wLast = t;
    try {
      await HomeWidget.saveWidgetData<String>('status', t);
      await HomeWidget.updateWidget(androidName: 'KairoWidget');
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
        if (mounted) await _push(context, Scaffold(appBar: _bar(context, 'Panel'), body: ControlPanel(s, compact: true)));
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
          final id = await s.newChat();
          if (id != null && mounted) await _push(context, MobileChatPage(s, id, autoSend: 'Abre esta web en la PC: $url'));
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
    s.client.state.removeListener(_rb);
    WidgetsBinding.instance.removeObserver(this);
    _n?.cancel();
    _qt?.cancel();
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
    if (!await confirmDialog(context, 'Permitir acción', summary.isEmpty ? '¿Permitir la acción pendiente?' : summary, ok: 'Permitir')) {
      live != null ? live.answerConfirm(false) : s.client.confirmReply(id, false);
      return;
    }
    if (!mounted || !await Guard.instance.verify(context, 'Aprobar: $summary')) return;
    live != null ? live.answerConfirm(true) : s.client.confirmReply(id, true);
    if (mounted) toast(context, 'Acción permitida');
  }

  void _openChat(String id) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MobileChatPage(s, id)));

  void _search(String v) {
    q = v;
    _qt?.cancel();
    if (v.trim().length < 2) {
      setState(() => results = null);
      return;
    }
    _qt = Timer(const Duration(milliseconds: 300), () async {
      try {
        final r = await s.client.chatSearch(v);
        if (mounted && q == v) setState(() => results = r);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final st = s.client.state.value;
    return Scaffold(
      floatingActionButton: s.online
          ? FloatingActionButton(
              backgroundColor: k.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              tooltip: 'Chat nuevo',
              onPressed: () async {
                final id = await s.newChat();
                if (id != null) _openChat(id);
              },
              child: const KIcon(KI.compose),
            )
          : null,
      body: SafeArea(
        child: RefreshIndicator(
          color: k.accent,
          onRefresh: () async {
            if (s.online) {
              await s.refresh();
            } else {
              await s.client.connect();
            }
          },
          child: CustomScrollView(slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  const KLogo(30, tile: true),
                  const SizedBox(width: 10),
                  KText('kairo', style: display(context, 22)),
                  KText('_', style: display(context, 22, col: k.accent)),
                  const Spacer(),
                  IconB(KI.gauge, tip: 'Panel y mando', size: 40, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                            appBar: AppBar(backgroundColor: K.of(context).bg, surfaceTintColor: Colors.transparent, title: KText('Panel', style: display(context, 20))),
                            body: ControlPanel(s, compact: true),
                          )))),
                  IconB(KI.sliders, tip: 'Ajustes', size: 40, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(s)))),
                ]),
              ),
            ),
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: _StatusCard(s, state: st))),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: TextField(
                  onChanged: _search,
                  enabled: s.online,
                  style: body(context, 14),
                  decoration: InputDecoration(
                    hintText: tr('Buscar en tus chats'),
                    prefixIcon: KIcon(KI.search, size: 19, color: k.mute),
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              sliver: SliverToBoxAdapter(child: Text(results == null ? '// RECIENTES' : '// RESULTADOS', style: label(context))),
            ),
            ..._list(context, k),
            const SliverToBoxAdapter(child: SizedBox(height: 90)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _list(BuildContext context, K k) {
    if (!s.online) {
      return [
        SliverToBoxAdapter(
          child: Empty(KI.cloudOff, 'La PC no está conectada', sub: 'Tus chats viven en la PC. Mientras tanto puedes preguntar a la IA o dejar tareas en cola.'),
        ),
      ];
    }
    final r = results;
    if (r != null) {
      if (r.isEmpty) return [const SliverToBoxAdapter(child: Empty(KI.searchOff, 'Sin coincidencias'))];
      return [SliverList.list(children: [for (final x in r) _tile(context, k, '${x['chatId']}', '${x['title']}', '${x['snippet']}')])];
    }
    if (s.chats.isEmpty) {
      return [const SliverToBoxAdapter(child: Empty(KI.chat, 'Aún no hay chats', sub: 'Pulsa el botón rojo para empezar'))];
    }
    return [
      SliverList.list(children: [
        for (final c in s.chats) _tile(context, k, '${c['id']}', '${c['title']}', hhmm(c['updated'] as int?), deletable: true, c: c),
        if (s.archivedCount > 0 || s.showArchived)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Btn(s.showArchived ? 'Volver a recientes' : 'Archivados (${s.archivedCount})',
                icon: s.showArchived ? KI.arrowBack : KI.archive, kind: BtnKind.ghost, small: true, onTap: () => setState(() => s.showArchived = !s.showArchived)),
          ),
      ])
    ];
  }

  Widget _tile(BuildContext context, K k, String id, String title, String sub, {bool deletable = false, Map<String, dynamic>? c}) {
    final w = InkWell(
      onTap: () => _openChat(id),
      onLongPress: c == null ? null : () => showChatMenu(context, s, c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: k.s1, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.line)),
            child: KIcon(KI.chat, size: 16, color: k.dim),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (c?['pinned'] == true) Padding(padding: const EdgeInsets.only(right: 6), child: KIcon(KI.pin, size: 13, color: k.mute)),
                if (c?['incognito'] == true) Padding(padding: const EdgeInsets.only(right: 6), child: KIcon(KI.incognito, size: 13, color: k.mute)),
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(context, 15, w: FontWeight.w600))),
              ]),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(context, 11, col: k.mute)),
            ]),
          ),
        ]),
      ),
    );
    if (!deletable) return w;
    return Dismissible(
      key: ValueKey(id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: k.accentSoft,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: KIcon(KI.trash, color: k.accent),
      ),
      confirmDismiss: (_) => confirmDialog(context, 'Borrar chat', '«$title» se borrará de la PC. Los recuerdos no se tocan.', ok: 'Borrar', danger: true),
      onDismissed: (_) async {
        final ok = await s.deleteChat(id);
        if (!ok && context.mounted) {
          toast(context, 'No se pudo borrar');
          await s.refresh();
        }
      },
      child: w,
    );
  }
}

Future<void> _push(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

PreferredSizeWidget _bar(BuildContext c, String t) =>
    AppBar(backgroundColor: K.of(c).bg, surfaceTintColor: Colors.transparent, title: Text(t, style: display(c, 18)));

/// Tarjeta de estado: conexión, encendido remoto, cola y preguntas sin PC.
class _StatusCard extends StatelessWidget {
  const _StatusCard(this.s, {required this.state});
  final Session s;
  final String state;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final (col, txt) = switch (state) {
      'conectado' => (k.green, 'PC conectada'),
      'conectando' || 'reconectando' => (k.amber, 'Conectando con la PC…'),
      'rechazado' => (k.accent, 'La PC rechazó este móvil (revocado)'),
      _ => (k.mute, 'PC apagada o sin conexión'),
    };
    return Panel(
      pad: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Dot(col),
          const SizedBox(width: 10),
          Expanded(child: Text(txt, style: body(context, 14, w: FontWeight.w600))),
          if (state == 'conectado')
            IconB(KI.halt, tip: 'Detener todo en la PC', color: k.accent, onTap: () async {
              try {
                await s.client.call('panic');
                if (context.mounted) toast(context, 'Todo detenido en la PC');
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo enviar la orden');
              }
            })
          else if (state != 'conectando')
            IconB(KI.refresh, tip: 'Reintentar', onTap: s.client.connect),
        ]),
        if (state == 'conectado') ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final a in <(String, KIconData, Future<void> Function())>[
                ('Panel', KI.gauge, () => _push(context, Scaffold(appBar: _bar(context, 'Panel'), body: ControlPanel(s, compact: true)))),
                ('Pantalla', KI.desktop, () async {
                  if (await Guard.instance.verify(context, 'Ver y controlar la pantalla de la PC', force: true) && context.mounted) {
                    await _push(context, RemoteScreenPage(s));
                  }
                }),
                ('Archivos', KI.folder, () => _push(context, TransferPage(s))),
                ('Manos libres', KI.car, () => _push(context, CarModePage(s))),
                ('AnyDesk', KI.remote, () async {
                  final id = await s.newChat();
                  if (id == null || !context.mounted) return;
                  await _push(context, MobileChatPage(s, id, autoSend: 'Abre AnyDesk para que me conecte desde el móvil (usa anydesk_connect) y dime el ID.'));
                }),
              ])
                Padding(padding: const EdgeInsets.only(right: 8), child: Btn(a.$1, icon: a.$2, small: true, onTap: a.$3)),
            ]),
          ),
        ],
        if (state != 'conectado') ...[
          ValueListenableBuilder<String>(
            valueListenable: s.client.wakeStatus,
            builder: (_, w, __) => w.isEmpty ? const SizedBox(height: 6) : Padding(padding: const EdgeInsets.only(top: 6), child: Text(w, style: dim(context, 12.5))),
          ),
          ValueListenableBuilder<List<String>>(
            valueListenable: s.client.queue,
            builder: (_, q, __) => q.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: KText('${q.length} tarea(s) en cola: se enviarán al conectar', style: mono(context, 11, col: k.amber)),
                  ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Btn('Encender PC', icon: KI.power, kind: BtnKind.primary, wide: true, small: true, onTap: () async {
                final ok = await s.client.wake();
                if (context.mounted && !ok) toast(context, s.client.wakeStatus.value);
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Btn('Preguntar a la IA', icon: KI.sparkle, wide: true, small: true,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfflineChatPage(s)))),
            ),
          ]),
        ],
      ]),
    );
  }
}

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
    final on = widget.s.online;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: k.bg,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        shape: Border(bottom: BorderSide(color: k.line)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ctl.title.isEmpty ? 'Chat' : ctl.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(context, 16, w: FontWeight.w500)),
          Row(children: [
            Dot(on ? k.green : k.mute, size: 6),
            const SizedBox(width: 6),
            Text(on ? (ctl.busy ? 'Kairo está trabajando…' : 'PC conectada') : 'Sin conexión', style: dim(context, 11.5)),
          ]),
        ]),
      ),
      body: SafeArea(top: false, child: ChatView(ctl, compact: true, enabled: on)),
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: k.bg,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: k.line)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KText('Modo sin PC', style: display(context, 16, w: FontWeight.w500)),
          Text(provider.isEmpty ? 'Solo preguntas · nada se ejecuta' : 'Respondiendo: $provider', style: dim(context, 11.5)),
        ]),
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: msgs.isEmpty && !busy
                ? const Empty(KI.sparkle, 'Pregunta lo que quieras',
                    sub: 'Escribe «enciende la PC y luego …» para dejar una tarea en cola y encenderla.')
                : ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
                    for (final m in msgs) _bubble(context, k, m.text, m.role == 'user'),
                    if (live.isNotEmpty) _bubble(context, k, '$live ▍', false),
                    if (busy && live.isEmpty) Padding(padding: const EdgeInsets.all(8), child: KText('Pensando…', style: dim(context, 12.5))),
                    if (err != null) Text(err!, style: body(context, 13, col: k.accent)),
                  ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  minLines: 1,
                  maxLines: 5,
                  style: body(context, 14.5),
                  decoration: InputDecoration(hintText: tr('Pregunta algo…')),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconB(KI.arrowUp, tip: 'Enviar', size: 44, color: k.accent, onTap: busy ? null : _send),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _bubble(BuildContext context, K k, String t, bool me) => Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(color: me ? k.s2 : Colors.transparent, borderRadius: BorderRadius.circular(14), border: me ? Border.all(color: k.line) : null),
          child: me ? Text(t, style: body(context, 14.5)) : RichBody(t, color: k.fg),
        ),
      );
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
                    Dot(on ? k.green : k.accent),
                    const SizedBox(width: 8),
                    Text(on ? 'Activo · esperando órdenes de encendido' : 'Detenido (¿Tailscale activo?)', style: dim(context, 13)),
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
                      KText('Escanea este código desde el móvil:\nKairo › Ajustes › Encendido › Puente', textAlign: TextAlign.center, style: dim(context, 13)),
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
                child: Text(l.isEmpty ? 'Sin actividad' : l.reversed.take(12).join('\n'), style: mono(context, 11)),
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
