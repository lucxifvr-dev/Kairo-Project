import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../actions/actions.dart' as act;
import '../ai/chain.dart';
import 'app.dart';
import 'chat.dart';
import 'chatmenu.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'onboarding.dart';
import 'panel.dart';
import 'tray.dart';
import '../notify.dart';
import 'settings.dart';
import 'titlebar.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell(this.s, {super.key});
  final Session s;
  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  Session get s => widget.s;
  bool side = true, log = true, settings = false, panel = false;
  int sec = 0;
  ChatController? chat;
  String q = '';
  List<Map<String, dynamic>>? results;
  StreamSubscription<String>? _n;
  Timer? _qt;

  @override
  void initState() {
    super.initState();
    s.addListener(_rebuild);
    _n = s.notices.stream.listen((t) => mounted ? toast(context, t) : null);
    _checkOnboard();
    KTray.instance.hiddenOnce.addListener(_trayHint);
  }

  bool onboard = false;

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
    s.removeListener(_rebuild);
    _n?.cancel();
    _qt?.cancel();
    chat?.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _open(String? id) {
    chat?.dispose();
    chat = id == null ? null : (ChatController(s.client, id, onChanged: s.refresh)..load());
    s.currentId = id;
    setState(() {
      settings = false;
      panel = false;
    });
  }

  Future<void> _new() async {
    final id = await s.newChat();
    if (id != null) _open(id);
  }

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
    if (onboard) {
      return Scaffold(
        body: Column(children: [
          const KTitleBar(),
          Expanded(
            child: Onboarding(s,
                onDone: () => setState(() => onboard = false),
                onOpenAis: () => setState(() {
                      onboard = false;
                      settings = true;
                      sec = 2;
                    })),
          ),
        ]),
      );
    }
    return Shortcuts(
      shortcuts: const {SingleActivator(LogicalKeyboardKey.keyN, control: true): _NewIntent()},
      child: Actions(
        actions: {_NewIntent: CallbackAction<_NewIntent>(onInvoke: (_) => _new())},
        child: Scaffold(
          body: Column(children: [
            const KTitleBar(),
            Expanded(child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: side ? 268 : 0,
              child: ClipRect(child: OverflowBox(alignment: Alignment.centerLeft, minWidth: 268, maxWidth: 268, child: _sidebar(k))),
            ),
            Expanded(child: settings ? _settings(k) : _center(k)),
            if (!settings)
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: log ? 300 : 0,
                child: ClipRect(child: OverflowBox(alignment: Alignment.centerLeft, minWidth: 300, maxWidth: 300, child: LogPanel(s))),
              ),
          ])),
          ]),
        ),
      ),
    );
  }

  Widget _sidebar(K k) {
    final list = results;
    return Container(
      decoration: BoxDecoration(color: k.s1, border: Border(right: BorderSide(color: k.line))),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const KLogo(26, tile: true),
          const SizedBox(width: 10),
          KText('kairo', style: display(context, 19)),
          KText('_', style: display(context, 19, col: k.accent)),
          const Spacer(),
          IconB(KI.incognito, tip: 'Chat incógnito (no se guarda ni se recuerda)', onTap: () async {
            final id = await s.newChat(incognito: true);
            if (id != null) _open(id);
          }),
          IconB(KI.compose, tip: 'Chat nuevo (Ctrl+N)', onTap: _new),
        ]),
        const SizedBox(height: 14),
        TextField(
          onChanged: _search,
          style: body(context, 13),
          decoration: InputDecoration(
            hintText: tr('Buscar en los chats'),
            prefixIcon: KIcon(KI.search, size: 17, color: k.mute),
            prefixIconConstraints: const BoxConstraints(minWidth: 36),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 4),
          child: Row(children: [
            Expanded(child: Text(list != null ? '// RESULTADOS' : (s.showArchived ? '// ARCHIVADOS' : '// RECIENTES'), style: label(context))),
            if (list == null && (s.archivedCount > 0 || s.showArchived))
              IconB(s.showArchived ? KI.arrowBack : KI.archive,
                  tip: s.showArchived ? 'Volver a recientes' : 'Ver archivados (${s.archivedCount})',
                  size: 26,
                  active: s.showArchived,
                  onTap: () => setState(() => s.showArchived = !s.showArchived)),
          ]),
        ),
        Expanded(
          child: list != null
              ? (list.isEmpty
                  ? const Empty(KI.searchOff, 'Sin coincidencias')
                  : ListView(children: [
                      for (final r in list)
                        _ChatTile(
                          title: '${r['title']}',
                          sub: '${r['snippet']}',
                          selected: s.currentId == r['chatId'],
                          onTap: () => _open('${r['chatId']}'),
                        ),
                    ]))
              : !s.online
                  ? const Empty(KI.cloudOff, 'Conectando con el anfitrión…')
                  : s.chats.isEmpty
                      ? const Empty(KI.chat, 'Aún no hay chats', sub: 'Empieza uno con Ctrl+N')
                      : ListView(children: [
                          for (final c in s.chats)
                            _ChatTile(
                              title: '${c['title']}',
                              sub: hhmm(c['updated'] as int?),
                              selected: s.currentId == c['id'] && !settings,
                              onTap: () => _open('${c['id']}'),
                              pinned: c['pinned'] == true,
                              incognito: c['incognito'] == true,
                              onMenu: (pos) => showChatMenu(context, s, c, at: pos, onDeleted: () {
                                if (chat?.id == c['id']) _open(null);
                              }),
                            ),
                        ]),
        ),
        const SizedBox(height: 8),
        _HostCard(s, onSettings: () => setState(() => settings = true)),
        const SizedBox(height: 10),
        const Center(child: Signature(size: 10)),
      ]),
    );
  }

  Widget _topBar(K k) {
    final h = s.host!;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.line))),
      child: Row(children: [
        IconB(KI.sidebar, tip: side ? 'Ocultar barra lateral' : 'Mostrar barra lateral', onTap: () => setState(() => side = !side)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(panel ? 'Panel de control' : chat == null ? '' : (chat!.title.isEmpty ? 'Chat' : chat!.title),
              overflow: TextOverflow.ellipsis, style: display(context, 16, w: FontWeight.w500)),
        ),
        ValueListenableBuilder<Map<String, ProviderState>>(
          valueListenable: h.chain.states,
          builder: (_, st, __) {
            final ok = h.chain.cfgs.value.where((c) => c.enabled && (st[c.id]?.status ?? '') == 'Disponible').toList();
            return Pill(ok.isEmpty ? 'Sin IA lista' : ok.first.name,
                color: ok.isEmpty ? k.amber : k.green,
                icon: KI.sparkle,
                tip: ok.isEmpty ? 'Configura una IA en Ajustes > IAs y límites' : 'IA principal disponible (${ok.length} en la cadena)',
                onTap: () => setState(() {
                      settings = true;
                      sec = 2;
                    }));
          },
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<bool>(
          valueListenable: act.Actions.screenEnabled,
          builder: (_, on, __) => Pill(on ? 'Pantalla: activa' : 'Pantalla: apagada',
              color: on ? k.accent : k.mute,
              tip: on ? 'La IA puede leer y controlar ventanas. Pulsa para desactivar.' : 'Pulsa para permitir el control de pantalla',
              onTap: () => h.setScreen(!on)),
        ),
        const SizedBox(width: 8),
        IconB(KI.gauge, tip: panel ? 'Volver al chat' : 'Panel de control', active: panel, onTap: () => setState(() => panel = !panel)),
        IconB(KI.halt, tip: 'Detener todo ahora', color: k.accent, onTap: () async {
          await h.panic();
          if (mounted) toast(context, 'Todo detenido: control de pantalla apagado y acciones canceladas');
        }),
        IconB(KI.log, tip: log ? 'Ocultar registro' : 'Mostrar registro', active: log, onTap: () => setState(() => log = !log)),
      ]),
    );
  }

  Widget _center(K k) => Column(children: [
        _topBar(k),
        Expanded(
          child: panel
              ? ControlPanel(s)
              : chat == null
              ? _Landing(onNew: _new, online: s.online)
              : ChatView(chat!, key: ValueKey(chat!.id), enabled: s.online),
        ),
      ]);

  Widget _settings(K k) => SettingsScreen(s, initial: sec, onBack: () => setState(() => settings = false), onSection: (i) => sec = i);
}

class _NewIntent extends Intent {
  const _NewIntent();
}

class _Landing extends StatelessWidget {
  const _Landing({required this.onNew, required this.online});
  final VoidCallback onNew;
  final bool online;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const KLogo(64, tile: true),
        const SizedBox(height: 22),
        Text.rich(TextSpan(children: [const TextSpan(text: 'kairo'), TextSpan(text: '_', style: TextStyle(color: k.accent))]), style: display(context, 40)),
        const SizedBox(height: 8),
        KText('Tu PC, a una orden de distancia.', style: dim(context, 15)),
        const SizedBox(height: 22),
        Btn('Chat nuevo', icon: KI.add, kind: BtnKind.primary, onTap: online ? onNew : null),
        const SizedBox(height: 10),
        KText('Ctrl + N', style: mono(context, 11, col: k.mute)),
      ]),
    );
  }
}

class _ChatTile extends StatefulWidget {
  const _ChatTile({required this.title, required this.sub, required this.selected, required this.onTap, this.onMenu, this.pinned = false, this.incognito = false});
  final String title, sub;
  final bool selected;
  final VoidCallback onTap;
  final void Function(Offset)? onMenu;
  final bool pinned, incognito;
  @override
  State<_ChatTile> createState() => _ChatTileState();
}

class _ChatTileState extends State<_ChatTile> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapDown: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: widget.selected ? k.s2 : (hover ? k.s2.withValues(alpha: .5) : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: widget.selected ? k.line2 : Colors.transparent),
          ),
          child: Row(children: [
            if (widget.selected) ...[Container(width: 3, height: 26, decoration: BoxDecoration(color: k.accent, borderRadius: BorderRadius.circular(2))), const SizedBox(width: 8)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(context, 13.5, w: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(widget.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(context, 10.5, col: k.mute)),
              ]),
            ),
            if (widget.onMenu != null && hover)
              Builder(
                builder: (bc) => IconB(KI.more, tip: 'Opciones', size: 28, onTap: () {
                  final box = bc.findRenderObject() as RenderBox;
                  widget.onMenu!(box.localToGlobal(Offset(0, box.size.height)));
                }),
              )
            else if (widget.pinned)
              Padding(padding: const EdgeInsets.only(right: 6), child: KIcon(KI.pin, size: 14, color: K.of(context).mute))
            else if (widget.incognito)
              Padding(padding: const EdgeInsets.only(right: 6), child: KIcon(KI.incognito, size: 14, color: K.of(context).mute)),
          ]),
        ),
      ),
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard(this.s, {required this.onSettings});
  final Session s;
  final VoidCallback onSettings;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final h = s.host!;
    return Panel(
      pad: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      color: k.bg,
      radius: 12,
      child: Row(children: [
        ValueListenableBuilder<String>(
          valueListenable: h.bindInfo,
          builder: (_, b, __) => Dot(b.contains('Tailscale)') ? k.green : (b == 'error' || b == 'detenido' ? k.accent : k.amber)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KText('Esta PC · anfitrión', style: body(context, 12.5, w: FontWeight.w600)),
            ValueListenableBuilder<int>(
              valueListenable: h.clients,
              builder: (_, n, __) => ValueListenableBuilder<String>(
                valueListenable: h.bindInfo,
                builder: (_, b, __) => Text(
                  b.contains('solo local') ? 'Tailscale no detectado' : '${n > 0 ? n - 1 : 0} móvil(es) en línea',
                  style: mono(context, 10.5, col: k.mute),
                ),
              ),
            ),
          ]),
        ),
        IconB(KI.sliders, tip: 'Ajustes', onTap: onSettings),
      ]),
    );
  }
}

/// Panel derecho: registro de acciones (persistente) y registro técnico.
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
    return Container(
      decoration: BoxDecoration(color: k.s1, border: Border(left: BorderSide(color: k.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.line))),
          child: Row(children: [
            KText('Registro', style: display(context, 15, w: FontWeight.w600)),
            const Spacer(),
            _Seg(const ['Acciones', 'Sistema'], tab, (i) => setState(() => tab = i)),
          ]),
        ),
        Expanded(
          child: tab == 0
              ? ValueListenableBuilder<List<Map<String, Object?>>>(
                  valueListenable: h.actionLog.recent,
                  builder: (_, l, __) => l.isEmpty
                      ? const Empty(KI.log, 'Sin acciones todavía', sub: 'Todo lo que Kairo haga en la PC aparecerá aquí')
                      : ListView(padding: const EdgeInsets.all(10), children: [for (final e in l.reversed.take(80)) _entry(context, k, e)]),
                )
              : ValueListenableBuilder<List<String>>(
                  valueListenable: h.logs,
                  builder: (_, l, __) => ListView(
                    padding: const EdgeInsets.all(12),
                    reverse: true,
                    children: [for (final x in l.reversed) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(x, style: mono(context, 10.5)))],
                  ),
                ),
        ),
      ]),
    );
  }

  Widget _entry(BuildContext context, K k, Map<String, Object?> e) {
    final ok = e['ok'] == true;
    final dec = '${e['decision']}';
    final col = dec == 'blocked' || dec == 'limit' ? k.accent : (dec == 'rejected' || dec == 'timeout' || dec == 'cancelled') ? k.amber : (ok ? k.green : k.accent);
    final lvl = switch ('${e['level']}') { 'confirm' => 'CONFIRMAR', 'blocked' => 'BLOQUEADA', _ => 'LIBRE' };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Dot(col, size: 6),
          const SizedBox(width: 7),
          Expanded(child: KText('${e['action']}', style: mono(context, 11.5, col: k.fg, w: FontWeight.w600))),
          Text(hhmm(e['ts'] as int?), style: mono(context, 10, col: k.mute)),
        ]),
        const SizedBox(height: 4),
        KText('${e['message']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: dim(context, 12)),
        const SizedBox(height: 4),
        KText('$lvl · ${_dec(dec)}${'${e['device']}'.isEmpty ? '' : ' · ${e['device']}'}', style: mono(context, 9.5, col: k.mute)),
      ]),
    );
  }

  String _dec(String d) => switch (d) {
        'approved' => 'aprobada',
        'rejected' => 'rechazada',
        'timeout' => 'sin respuesta',
        'cancelled' => 'cancelada',
        'blocked' => 'bloqueada',
        'limit' => 'límite',
        _ => 'automática',
      };
}

class _Seg extends StatelessWidget {
  const _Seg(this.items, this.sel, this.on);
  final List<String> items;
  final int sel;
  final ValueChanged<int> on;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(9), border: Border.all(color: k.line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < items.length; i++)
          GestureDetector(
            onTap: () => on(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: sel == i ? k.s2 : Colors.transparent, borderRadius: BorderRadius.circular(6)),
              child: Text(items[i], style: ts(11.5, w: FontWeight.w600, c: sel == i ? k.fg : k.mute)),
            ),
          ),
      ]),
    );
  }
}
