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
import 'mobile.dart';
import 'tray.dart';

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
          themeMode: Prefs.instance.mode,
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(Prefs.instance.textScale)),
            child: Listener(
              onPointerDown: (_) => Guard.instance.activity(),
              child: ListenableBuilder(
                listenable: Guard.instance,
                builder: (_, __) => Stack(children: [
                  child ?? const SizedBox.shrink(),
                  if (Guard.instance.locked) const Positioned.fill(child: LockScreen()),
                ]),
              ),
            ),
          ),
          home: const Root(),
        ),
      );
}

/// Estado compartido de la app: conexión, lista de chats y (en Windows) el anfitrión.
class Session extends ChangeNotifier {
  Session({this.host});
  final HostServer? host;
  final client = ClientConn();
  final phoneChain = AiChain(); // IAs del móvil para el modo PC apagada
  List<Map<String, dynamic>> all = [];
  bool showArchived = false;
  List<Map<String, dynamic>> get chats => [for (final c in all) if ((c['archived'] == true) == showArchived) c];
  int get archivedCount => all.where((c) => c['archived'] == true).length;
  String? currentId;
  bool listLoading = false;
  StreamSubscription<String>? _notes;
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
  late final Session s = Session(host: Platform.isWindows ? HostServer() : null);
  bool ready = false, bridge = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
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

class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const KLogo(56, tile: true),
            const SizedBox(height: 18),
            SizedBox(width: 120, child: LinearProgressIndicator(minHeight: 2, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 28),
            const Signature(),
          ]),
        ),
      );
}
