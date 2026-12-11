import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../ai/chain.dart';
import '../net/bridge.dart';
import '../net/client.dart';
import '../net/host.dart';
import '../notify.dart';
import '../prefs.dart';
import 'chat.dart';
import 'desktop.dart';
import 'guard.dart';
import 'kit.dart';
import 'lock.dart';
import 'mobile.dart';
import 'titlebar.dart' show winMin;
import 'tray.dart';
import 'mini.dart';
import 'pc.dart';

class KairoApp extends StatelessWidget {
  const KairoApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.instance,
        builder: (_, __) => MaterialApp(
          title: 'Kairo',
          debugShowCheckedModeBanner: false,
          theme: kairoTheme(Brightness.light),
          darkTheme: kairoTheme(Brightness.dark),
          themeMode: Prefs.instance.effectiveMode,
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(Prefs.instance.textScale)),
            child: Listener(
              onPointerDown: (_) => Guard.instance.activity(),
              child: ListenableBuilder(
                listenable: Guard.instance,
                builder: (_, __) => ValueListenableBuilder<bool>(
                  valueListenable: KTray.instance.menuOpen,
                  builder: (_, menu, __) => ValueListenableBuilder<double?>(
                    valueListenable: LockWindow.instance.t,
                    builder: (_, opening, __) {
                      final locked = Guard.instance.locked || opening != null;
                      return KBg(
                        child: Stack(children: [
                          // Solo se escala la app: el menú de la bandeja, el bloqueo y el modo mini tienen su propio tamaño.
                          Positioned.fill(child: ExcludeFocus(excluding: locked || menu, child: _Min(child: UiScale(scale: Prefs.instance.uiScale, child: child ?? const SizedBox.shrink())))),
                          if (locked) const Positioned.fill(child: LockScreen()),
                          // El menú de la bandeja se dibuja encima de todo (la ventana se ha encogido a su tamaño).
                          if (menu) const Positioned.fill(child: TrayMenuView()),
                          // Modo mini: ventanita flotante con la hora, lo que viene y la música.
                          ValueListenableBuilder<bool>(
                            valueListenable: MiniMode.instance.active,
                            builder: (_, on, __) => on && !menu ? const Positioned.fill(child: MiniView()) : const SizedBox.shrink(),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          home: const Root(),
        ),
      );
}

/// En las ventanas pequeñas (bloqueo, bandeja, mini) la app sigue dibujada detrás a un tamaño mínimo, sin apretarse.
class _Min extends StatelessWidget {
  const _Min({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return child;
    final m = MediaQuery.of(context), z = m.size;
    if (z.width >= winMin.width && z.height >= winMin.height) return child;
    final s = Size(z.width < winMin.width ? winMin.width : z.width, z.height < winMin.height ? winMin.height : z.height);
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: s.width,
        maxWidth: s.width,
        minHeight: s.height,
        maxHeight: s.height,
        child: MediaQuery(data: m.copyWith(size: s), child: child),
      ),
    );
  }
}

/// Estado compartido de la app: conexión, lista de chats y (en Windows) el anfitrión.
class Session extends ChangeNotifier {
  Session({this.host});
  final HostServer? host;
  final client = ClientConn();

  /// Datos en vivo de la PC (el día, música, sonido…), compartidos por todas las pantallas.
  late final PcState pc = PcState(this);
  final phoneChain = AiChain(); // IAs del móvil para el modo PC apagada
  List<Map<String, dynamic>> all = [];
  bool showArchived = false;
  List<Map<String, dynamic>> get chats => [for (final c in all) if ((c['archived'] == true) == showArchived) c];
  int get archivedCount => all.where((c) => c['archived'] == true).length;
  String? currentId;
  bool listLoading = false;
  StreamSubscription<String>? _notes;
  StreamSubscription<void>? _chg;
  bool listLoaded = false; // ya se recibió la lista al menos una vez
  final notices = StreamController<String>.broadcast();

  bool get isHost => host != null;

  /// Confirmación que el usuario quiso aprobar desde la notificación (se completa en la app con huella).
  ({String id, String summary})? pendingApprove;
  bool get online => client.state.value == 'conectado';

  String _lang = Prefs.instance.lang;

  Future<void> init() async {
    // El idioma de la interfaz también cambia el de las respuestas de la IA (se guarda en la PC).
    Prefs.instance.addListener(() {
      if (Prefs.instance.lang == _lang) return;
      _lang = Prefs.instance.lang;
      if (online) unawaited(client.call('settings_set', {'key': 'lang', 'value': _lang}).then((_) {}, onError: (Object _) {}));
    });
    _notes = client.notices.listen((t) {
      notices.add(t);
      Notifier.instance.show('Kairo', t);
    });
    _chg = client.chatChanges.listen((_) => refresh());
    client.state.addListener(_onState);
    // Botones de las notificaciones: «Rechazar» directo; «Permitir» pasa por la tarjeta del chat (con huella si está activa).
    Notifier.instance.onAction = (action, payload) {
      final cut = payload.indexOf('|');
      final id = cut < 0 ? payload : payload.substring(0, cut);
      if (id.isEmpty) return;
      final live = ChatController.live.where((c) => '${c.confirm?['id']}' == id).firstOrNull;
      if (action == 'reject') {
        live != null ? live.answerConfirm(false) : client.confirmReply(id, false);
      } else if (action == 'approve') {
        pendingApprove = (id: id, summary: cut < 0 ? '' : payload.substring(cut + 1));
        notifyListeners();
      }
    };
    final h = host;
    if (h != null) {
      await h.start();
      await KTray.instance.init(h);
      final cr = await h.localCredentials();
      await client.connectLocal(h.localPort, cr.id, cr.token);
    } else {
      await phoneChain.load();
      await client.loadSaved();
      if (client.paired.value) {
        unawaited(client.connect());
        unawaited(Notifier.instance.startService());
      }
      client.paired.addListener(() {
        if (client.paired.value) unawaited(Notifier.instance.startService());
      });
    }
  }

  Future<void> _onState() async {
    notifyListeners();
    if (!online) return;
    await refresh();
    if (!isHost) {
      try {
        await phoneChain.importCfg(await client.aiExport()); // copia para usar las IAs con la PC apagada
      } catch (_) {}
      await _runQueue();
    }
  }

  /// Tareas que se dejaron en cola con la PC apagada: se envían al conectar, cada una en su chat.
  Future<void> _runQueue() async {
    final q = [...client.queue.value];
    if (q.isEmpty) return;
    await client.queueClear();
    for (final t in q) {
      try {
        final id = await client.chatNew();
        client.chatSend(id, t).listen((_) {}, onError: (Object _) {});
        notices.add('Tarea en cola enviada a la PC: $t');
      } catch (_) {
        await client.queueAdd(t);
      }
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (!online) return;
    listLoading = true;
    notifyListeners();
    try {
      all = await client.chatList();
      listLoaded = true;
    } catch (_) {}
    listLoading = false;
    notifyListeners();
  }

  Future<String?> newChat({bool incognito = false}) async {
    try {
      final id = incognito ? '${(await client.q('chat_new2', {'incognito': true}))['id']}' : await client.chatNew();
      currentId = id;
      await refresh();
      return id;
    } catch (_) {
      notices.add('No se pudo crear el chat (sin conexión con la PC)');
      return null;
    }
  }

  Future<bool> meta(String id, {String? title, bool? pinned, bool? archived}) async {
    try {
      await client.call('chat_meta', {'chatId': id, 'title': ?title, 'pinned': ?pinned, 'archived': ?archived});
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteChat(String id) async {
    try {
      await client.call('chat_delete', {'chatId': id});
      if (currentId == id) currentId = null;
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _notes?.cancel();
    _chg?.cancel();
    notices.close();
    client.state.removeListener(_onState);
    super.dispose();
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  late final Session s = Session(host: Platform.isWindows || Platform.isLinux || Platform.isMacOS ? HostServer() : null);
  bool ready = false, bridge = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    MiniMode.instance.session = s;
    await Guard.instance.load();
    if (!s.isHost) {
      await Notifier.instance.init();
      if (await BridgeServer.instance.wantedOnStart()) {
        bridge = true;
        await BridgeServer.instance.start();
      }
    }
    if (!bridge) await s.init();
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Splash();
    if (bridge) return BridgePage(onExit: () async {
      await BridgeServer.instance.stop();
      await s.init();
      setState(() => bridge = false);
    });
    if (s.isHost) return DesktopShell(s);
    return ValueListenableBuilder<bool>(
      valueListenable: s.client.paired,
      builder: (_, paired, __) => paired
          ? MobileHome(s)
          : Welcome(s, onBridge: () async {
              final err = await BridgeServer.instance.start();
              if (!context.mounted) return;
              if (err != null) {
                toast(context, err);
              } else {
                setState(() => bridge = true);
              }
            }),
    );
  }
}

/// Arranque: el símbolo aparece y la línea de luz se abre. No retrasa el arranque.
class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Appear(dy: 0, ms: 500, child: KLogo(96)),
          const SizedBox(height: 26),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 120),
            duration: Duration(milliseconds: motionOn ? 900 : 0),
            curve: Curves.easeOutCubic,
            builder: (_, w, __) => SizedBox(width: w, child: const NowLine()),
          ),
        ]),
      );
}
