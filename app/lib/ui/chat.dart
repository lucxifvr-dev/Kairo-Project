import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import '../net/client.dart';
import '../notify.dart';
import 'i18n.dart';
import 'icons.dart';
import 'guard.dart';
import '../prefs.dart';
import 'kit.dart';
import 'sfx.dart';
import 'voice.dart';
import 'winshape.dart' show windowsDictation;

/// Estado de un chat conectado al anfitrión (mismo código en la PC y el móvil).
class ChatController extends ChangeNotifier {
  ChatController(this.c, this.id, {this.onChanged}) {
    live.add(this);
  }

  /// Chats abiertos ahora mismo (para responder confirmaciones desde la notificación).
  static final live = <ChatController>{};
  final ClientConn c;
  final String id;
  final VoidCallback? onChanged; // p. ej. refrescar la lista de chats
  List<Map<String, dynamic>> msgs = [];
  String streaming = '', usage = '', title = '';
  String? err;
  bool busy = false, loading = true, _disposed = false;
  Map<String, dynamic>? confirm, help;
  Timer? _poll;

  void _n() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    live.remove(this);
    _disposed = true;
    _poll?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> _parse(Map<String, dynamic> chat) {
    title = '${chat['title'] ?? ''}';
    return [for (final m in chat['messages'] as List) Map<String, dynamic>.from(m as Map)];
  }

  Future<void> load() async {
    try {
      final r = await c.chatOpenB(id);
      msgs = _parse(r.chat);
      busy = r.busy;
      err = null;
      if (r.busy) _startPoll();
    } catch (e) {
      err = 'No se pudo abrir el chat: ${e is StateError ? e.message : e.runtimeType}';
    }
    loading = false;
    _n();
  }

  /// El PC sigue trabajando en este chat (p. ej. tras reconectar): refresca hasta que termine.
  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final r = await c.chatOpenB(id);
        msgs = _parse(r.chat);
        if (!r.busy) {
          _poll?.cancel();
          busy = false;
          onChanged?.call();
        }
        _n();
      } catch (_) {}
    });
  }

  void send(String t) {
    t = t.trim();
    if (t.isEmpty || busy) return;
    if (t.length > 8000) {
      err = 'El mensaje es demasiado largo (máx. 8000 caracteres)';
      _n();
      return;
    }
    msgs = [...msgs, {'role': 'user', 'text': t}];
    streaming = '';
    usage = '';
    err = null;
    busy = true;
    _n();
    Sfx.play('send');
    c.chatSend(id, t).listen(_onEvent, onError: (Object _) {
      err = 'Conexión perdida. La respuesta se guarda en la PC: vuelve a abrir el chat al reconectar.';
      busy = false;
      confirm = help = null;
      _n();
    });
  }

  void _flush() {
    if (streaming.isNotEmpty) {
      msgs = [...msgs, {'role': 'model', 'text': streaming}];
      streaming = '';
    }
  }

  void _onEvent(dynamic e) {
    final p = Map<String, dynamic>.from(e.payload as Map);
    switch (e.type as String) {
      case 'confirm_request':
        confirm = p;
        Notifier.instance.showConfirm('${p['id']}', '${p['summary'] ?? ''}');
        Sfx.play('attention');
      case 'help_request':
        help = p;
        Notifier.instance.show('Kairo necesita tu ayuda', '${p['message'] ?? ''}');
      case 'chat_reset':
        streaming = '';
      case 'chat_delta':
        help = null;
        streaming += '${p['text']}';
      case 'chat_action':
        confirm = null;
        _flush();
        msgs = [...msgs, {'role': 'action', 'text': '${p['text']}', 'ok': p['ok'], 'image': ?p['image']}];
      case 'chat_done':
        confirm = help = null;
        final fin = streaming;
        _flush();
        final prov = '${p['provider'] ?? ''}', u = '${p['usage'] ?? ''}';
        usage = [prov, u].where((x) => x.isNotEmpty).join(' · ');
        busy = false;
        Sfx.play('done');
        Notifier.instance.show('Kairo terminó', fin.isNotEmpty ? fin : 'Tarea terminada');
        // Respuestas por voz en la PC (Ajustes › General). Sin el formato Markdown.
        if (Prefs.instance.speakReplies && fin.trim().isNotEmpty && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
          unawaited(Voice.instance.say(fin.replaceAll(RegExp(r'[*_`#>|]'), '')));
        }
        onChanged?.call();
      case 'chat_error':
        confirm = help = null;
        _flush();
        err = '${p['message']}';
        busy = false;
        Sfx.play('error');
        onChanged?.call();
    }
    _n();
  }

  void cancel() {
    c.chatCancel(id);
    confirm = help = null;
    _n();
  }

  void answerConfirm(bool ok) {
    final x = confirm;
    if (x == null) return;
    c.confirmReply('${x['id']}', ok);
    confirm = null;
    _n();
  }

  Future<void> answerHelp(String choice) async {
    final x = help;
    if (x == null) return;
    help = null;
    _n();
    try {
      await c.call('help_reply', {'id': '${x['id']}', 'choice': choice});
    } catch (_) {
      err = 'No se pudo enviar la respuesta';
      _n();
    }
  }
}

/// Conversación: tus órdenes como titulares, las respuestas como texto y las tarjetas de permiso o ayuda.
class ChatFeed extends StatefulWidget {
  const ChatFeed(this.ctl, {super.key, this.compact = false, this.enabled = true, this.padding = EdgeInsets.zero, this.onPick});
  final ChatController ctl;
  final bool compact, enabled;
  final EdgeInsets padding;
  final ValueChanged<String>? onPick; // ideas cuando el chat está vacío
  @override
  State<ChatFeed> createState() => _ChatFeedState();
}

class _ChatFeedState extends State<ChatFeed> {
  final scroll = ScrollController();
  ChatController get c => widget.ctl;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
    _bottom();
  }

  @override
  void didUpdateWidget(ChatFeed o) {
    super.didUpdateWidget(o);
    if (o.ctl != c) {
      o.ctl.removeListener(_changed);
      c.addListener(_changed);
      _bottom();
    }
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    scroll.dispose();
    super.dispose();
  }

  /// Baja al final. Se repite unos cuadros: la lista va midiendo los mensajes según aparecen.
  void _bottom([int n = 4]) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
        if (n > 0) {
          WidgetsBinding.instance.scheduleFrame();
          _bottom(n - 1);
        }
      });

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _bottom();
  }

  @override
  Widget build(BuildContext context) {
    if (c.loading) return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
    if (c.msgs.isEmpty && !c.busy) return _Hello(compact: widget.compact, onPick: widget.onPick ?? (_) {});
    final k = K.of(context);
    final can = widget.enabled && !c.busy;
    final items = <Widget>[
      for (final (i, m) in c.msgs.indexed) _msg(context, m, i),
      if (c.streaming.isNotEmpty) _model(context, c.streaming, live: true),
      if (c.busy && c.streaming.isEmpty && c.confirm == null && c.help == null) const _Typing(),
      if (c.confirm != null && !widget.compact) ConfirmCard(c),
      if (c.help != null) _HelpCard(c),
      if (c.err != null) _ErrorLine(c.err!, onWhy: can ? () => c.send('Explícame en lenguaje sencillo qué significa este error y cómo solucionarlo: ${c.err}') : null),
      if (!c.busy && c.usage.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.usage, style: ts(12, c: k.mute))),
    ];
    return SelectionArea(
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView(
          controller: scroll,
          padding: widget.padding,
          children: [for (final w in items) Align(alignment: Alignment.centerLeft, child: Appear(child: w))],
        ),
      ),
    );
  }

  Widget _msg(BuildContext context, Map<String, dynamic> m, int i) {
    final t = '${m['text']}';
    return switch (m['role']) {
      'user' => _user(context, t, i),
      'action' => _ActionLine(t,
          image: m['image'] as String?,
          onWhy: widget.enabled && t.startsWith('✗') ? () => c.send('Explícame en lenguaje sencillo por qué falló esto y qué puedo hacer: $t') : null),
      _ => _model(context, t),
    };
  }

  Widget _user(BuildContext context, String t, int i) {
    final big = t.length <= 160;
    return Padding(
      padding: EdgeInsets.only(top: i == 0 ? (widget.compact ? 8 : 4) : 34, bottom: widget.compact ? 12 : 14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Text(t, style: big ? display(context, 26) : ts(17, w: FontWeight.w600, c: K.of(context).fg, h: 1.4)),
      ),
    );
  }

  Widget _model(BuildContext context, String t, {bool live = false}) {
    final k = K.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RichBody(t + (live ? ' ▍' : ''), color: k.fg, size: widget.compact ? 16.5 : 16),
          if (!live)
            Transform.translate(
              offset: const Offset(-6, 0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconB(KI.speaker, tip: 'Leer en voz alta', size: 28, color: k.mute, onTap: () => Voice.instance.say(t)),
                IconB(KI.clip, tip: 'Copiar', size: 28, color: k.mute, onTap: () {
                  Clipboard.setData(ClipboardData(text: t));
                  toast(context, 'Copiado');
                }),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Caja para pedir cosas: cápsula de cristal que se sienta sobre la línea de «ahora».
class Composer extends StatefulWidget {
  const Composer({super.key, required this.onSend, this.busy = false, this.onStop, this.enabled = true, this.controller, this.focus, this.height = 64, this.hint = 'Pide algo a tu PC', this.onVoice, this.autofocus = false});
  final void Function(String text) onSend;
  final bool busy, enabled, autofocus;
  final VoidCallback? onStop, onVoice;
  final TextEditingController? controller;
  final FocusNode? focus;
  final double height;
  final String hint;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final text = widget.controller ?? TextEditingController();
  late final focus = widget.focus ?? FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? focus.requestFocus() : null);
  }

  @override
  void dispose() {
    if (widget.controller == null) text.dispose();
    if (widget.focus == null) focus.dispose();
    super.dispose();
  }

  void _send() {
    final t = text.text.trim();
    if (!widget.enabled || widget.busy || t.isEmpty) return;
    // Atajos de texto propios: «/gg» → la frase guardada en Ajustes.
    final snip = t.startsWith('/') ? Prefs.instance.snippets[t.substring(1).toLowerCase()] : null;
    text.clear();
    widget.onSend(snip ?? t);
    focus.requestFocus();
  }

  Future<void> _attach() async {
    final r = await FilePicker.pickFiles();
    addFiles(text, [for (final f in r) f.path ?? ''].where((p) => p.isNotEmpty).toList());
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final small = widget.height < 64;
    final go = small ? 44.0 : 44.0;
    final desk = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Glass(
      kind: GlassKind.bar,
      radius: widget.height / 2,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.height),
        child: Padding(
          padding: EdgeInsets.fromLTRB(small ? 22 : 26, 0, small ? 8 : 10, 0),
          child: Row(children: [
            Expanded(
              child: Focus(
                onKeyEvent: (n, e) {
                  if (desk && e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
                    _send();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  controller: text,
                  focusNode: focus,
                  enabled: widget.enabled,
                  minLines: 1,
                  maxLines: 6,
                  maxLength: 8000,
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  style: ts(17, c: k.fg),
                  cursorWidth: 1.6,
                  textInputAction: desk ? TextInputAction.newline : TextInputAction.send,
                  onSubmitted: desk ? null : (_) => _send(),
                  decoration: InputDecoration(
                    hintText: tr(widget.enabled ? widget.hint : 'Sin conexión con la PC'),
                    hintStyle: ts(17, c: k.mute),
                    hintMaxLines: 1,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            ListenableBuilder(
              listenable: text,
              builder: (_, __) {
                final has = text.text.trim().isNotEmpty;
                return Row(mainAxisSize: MainAxisSize.min, children: [
                  if (desk) ...[
                    IconB(KI.add, tip: 'Adjuntar archivos', size: 40, iconSize: 20, color: k.mute, onTap: widget.enabled ? _attach : null),
                    const SizedBox(width: 4),
                    IconB(KI.mic, tip: 'Dictar', size: 40, iconSize: 20, color: k.mute, onTap: widget.enabled
                        ? () {
                            focus.requestFocus();
                            windowsDictation();
                          }
                        : null),
                    const SizedBox(width: 4),
                  ],
                  if (widget.busy)
                    IconB(KI.stop, tip: 'Detener', size: go, iconSize: 20, metal: true, onTap: widget.onStop)
                  else if (!desk && !has && widget.onVoice != null)
                    IconB(KI.mic, tip: 'Hablar', size: go, iconSize: 21, metal: true, onTap: widget.onVoice)
                  else
                    IconB(KI.arrowUp, tip: 'Enviar', size: go, iconSize: 20, metal: true, onTap: _send),
                ]);
              },
            ),
          ]),
        ),
      ),
    );
  }
}

/// Añade rutas de archivos al texto para que Kairo los lea, mueva o resuma.
void addFiles(TextEditingController text, List<String> paths) {
  if (paths.isEmpty) return;
  final l = paths.take(10).toList();
  final add = l.length == 1 ? 'Archivo: "${l.first}"' : 'Archivos:\n${l.map((p) => '- "$p"').join('\n')}';
  text.text = text.text.trim().isEmpty ? '$add\n' : '${text.text.trimRight()}\n$add\n';
  text.selection = TextSelection.collapsed(offset: text.text.length);
}

/// Soltar archivos sobre la ventana (solo en la PC).
class FileDrop extends StatefulWidget {
  const FileDrop({super.key, required this.child, required this.onFiles});
  final Widget child;
  final ValueChanged<List<String>> onFiles;
  @override
  State<FileDrop> createState() => _FileDropState();
}

class _FileDropState extends State<FileDrop> {
  bool over = false;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return DropTarget(
      onDragEntered: (_) => setState(() => over = true),
      onDragExited: (_) => setState(() => over = false),
      onDragDone: (d) {
        setState(() => over = false);
        widget.onFiles([for (final f in d.files) f.path].where((p) => p.isNotEmpty).toList());
      },
      child: Stack(fit: StackFit.expand, children: [
        widget.child,
        if (over)
          IgnorePointer(
            child: Container(
              margin: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: k.accent.withValues(alpha: .08), borderRadius: BorderRadius.circular(24), border: Border.all(color: k.accent, width: 1.5)),
              alignment: Alignment.center,
              child: Glass(kind: GlassKind.bar, radius: 24, pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 12), child: KText('Suelta aquí para añadir los archivos al mensaje', style: ts(15, w: FontWeight.w500, c: k.fg))),
            ),
          ),
      ]),
    );
  }
}

/// Chat completo para el móvil: conversación y caja de escribir.
class ChatView extends StatefulWidget {
  const ChatView(this.ctl, {super.key, this.enabled = true, this.onVoice});
  final ChatController ctl;
  final bool enabled;
  final VoidCallback? onVoice;
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final text = TextEditingController();
  final focus = FocusNode();
  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ctl,
        builder: (context, _) => Column(children: [
          Expanded(
            child: ClipRect(
              child: ChatFeed(widget.ctl, compact: true, enabled: widget.enabled, padding: const EdgeInsets.fromLTRB(24, 6, 24, 18), onPick: (s) {
                text.text = s;
                focus.requestFocus();
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Composer(
              controller: text,
              focus: focus,
              height: 60,
              enabled: widget.enabled,
              busy: widget.ctl.busy,
              onStop: widget.ctl.cancel,
              onSend: widget.ctl.send,
              onVoice: widget.onVoice,
            ),
          ),
        ]),
      );
}

/// Texto de la IA con negritas, `código` y bloques ``` en monoespaciada.
class RichBody extends StatelessWidget {
  const RichBody(this.text, {super.key, required this.color, this.size = 16});
  final String text;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final parts = text.split('```');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < parts.length; i++)
        if (i.isOdd)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: k.q, borderRadius: BorderRadius.circular(14)),
            child: Text(parts[i].replaceFirst(RegExp(r'^[a-zA-Z0-9_+-]*\n'), '').trimRight(), style: code(context, 13)),
          )
        else if (parts[i].trim().isNotEmpty)
          Text.rich(TextSpan(children: _inline(context, _lists(parts[i].trim()))), style: ts(size, c: color, h: 1.6)),
    ]);
  }

  /// Viñetas de markdown («* », «- ») y títulos («# ») a texto limpio.
  static String _lists(String s) => s
      .split('\n')
      .map((l) => l.replaceFirstMapped(RegExp(r'^(\s*)[*-]\s+'), (m) => '${m[1]}•  ').replaceFirst(RegExp(r'^#{1,4}\s+'), ''))
      .join('\n');

  List<InlineSpan> _inline(BuildContext context, String s) {
    final k = K.of(context);
    final out = <InlineSpan>[];
    final rx = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    var last = 0;
    for (final m in rx.allMatches(s)) {
      if (m.start > last) out.add(TextSpan(text: s.substring(last, m.start)));
      if (m.group(1) != null) {
        out.add(TextSpan(text: m.group(1), style: ts(size, w: FontWeight.w600, c: k.fg, h: 1.6)));
      } else {
        out.add(TextSpan(text: m.group(2), style: code(context, size - 2, col: k.act)));
      }
      last = m.end;
    }
    if (last < s.length) out.add(TextSpan(text: s.substring(last)));
    return out;
  }
}

/// Línea de acción ejecutada (resultado real devuelto por la PC).
class _ActionLine extends StatelessWidget {
  const _ActionLine(this.text, {this.image, this.onWhy});
  final String text;
  final String? image;
  final VoidCallback? onWhy;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final (icon, col, t) = switch (text.isEmpty ? '' : text.substring(0, 1)) {
      '✓' => (KI.check, k.accent, text.substring(1).trim()),
      '✗' => (KI.close, k.bad, text.substring(1).trim()),
      '⚠' => (KI.warning, k.amber, text.substring(1).trim()),
      '⏳' || '⏰' => (KI.clock, k.amber, text.substring(1).trim()),
      _ => (KI.bolt, k.mute, text),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: KIcon(icon, size: 17, color: col)),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: ts(14.5, c: k.ink2)),
              if (image != null) _Thumb(image!),
            ]),
          ),
          if (onWhy != null) ...[const SizedBox(width: 12), Btn('¿Por qué?', small: true, onTap: onWhy)],
        ]),
      ),
    );
  }
}

String _ago(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inDays >= 60) return 'hace ${d.inDays ~/ 30} meses';
  if (d.inDays >= 30) return 'hace un mes';
  if (d.inDays >= 2) return 'hace ${d.inDays} días';
  if (d.inDays == 1) return 'ayer';
  return d.inHours >= 1 ? 'hace ${d.inHours} h' : 'hace un momento';
}

String sizeText(num b) {
  if (b >= 1 << 30) return '${(b / (1 << 30)).toStringAsFixed(1).replaceAll('.', ',')} GB';
  if (b >= 1 << 20) return '${(b / (1 << 20)).toStringAsFixed(b > 10 << 20 ? 0 : 1).replaceAll('.', ',')} MB';
  return '${(b / 1024).ceil()} KB';
}

/// Qué dice la tarjeta de permiso según la acción: (aceptar, rechazar, aclaración).
(String, String, String) confirmWords(Map<String, dynamic> p) {
  final s = '${p['summary']}';
  const wait = 'Aún no se ha hecho nada';
  return switch ('${p['action']}') {
    'delete_to_recycle' => ('Borrar', 'No borrar', 'Podrás recuperarlo de la Papelera'),
    'power_action' when s.startsWith('Apagar') => ('Apagar', 'Dejarla encendida', 'Tendrás 30 segundos para cancelarlo'),
    'power_action' when s.startsWith('Reiniciar') => ('Reiniciar', 'Ahora no', 'Tendrás 30 segundos para cancelarlo'),
    'power_action' => ('Suspender', 'Ahora no', wait),
    'move_path' => ('Mover', 'No mover', wait),
    'modify_file' => ('Cambiar', 'Dejarlo igual', 'Se guarda una copia de cómo estaba'),
    'close_app' => ('Cerrar', 'No cerrar', wait),
    'uninstall_program' => ('Desinstalar', 'No', wait),
    _ => ('Permitir', 'No permitir', 'Si no respondes en 2 minutos se cancela'),
  };
}

/// Tarjeta de permiso: qué va a pasar, con qué archivos, y dos botones claros.
class ConfirmCard extends StatelessWidget {
  const ConfirmCard(this.c, {super.key});
  final ChatController c;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final p = c.confirm!;
    final (yes, no, hint) = confirmWords(p);
    final items = [for (final x in (p['items'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    final more = (p['more'] as num?)?.toInt() ?? 0;
    final phone = MediaQuery.sizeOf(context).width < 600;
    Future<void> allow() async {
      if (await Guard.instance.verify(context, 'Aprobar: ${p['summary']}')) c.answerConfirm(true);
    }

    final buttons = [Btn(no, wide: phone, onTap: () => c.answerConfirm(false)), const SizedBox(width: 10, height: 10), Btn(yes, kind: BtnKind.primary, wide: phone, onTap: allow)];
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 14),
      child: Glass(
        pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('${p['summary']}', style: ts(17, w: FontWeight.w600, c: k.fg, h: 1.3))),
            if (p['bytes'] is num) Padding(padding: const EdgeInsets.only(left: 12), child: Text(tr(sizeText(p['bytes'] as num)), style: ts(17, w: FontWeight.w600, c: k.fg, h: 1.3))),
          ]),
          const SizedBox(height: 8),
          for (final (i, x) in items.indexed)
            Container(
              constraints: const BoxConstraints(minHeight: 42),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == items.length - 1 && more == 0 ? Colors.transparent : k.line))),
              child: Row(children: [
                Expanded(child: Text('${x['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, c: k.fg))),
                if (x['ts'] is int) Text(_ago(x['ts'] as int), style: ts(13, c: k.mute)),
              ]),
            ),
          if (more > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Text(tr('y $more más'), style: ts(13, c: k.mute))),
          const SizedBox(height: 14),
          if (phone) ...[
            Text(tr(hint), style: ts(13, c: k.mute)),
            const SizedBox(height: 14),
            ...buttons.reversed,
          ] else
            Row(children: [Expanded(child: Text(tr(hint), style: ts(13, c: k.mute))), ...buttons]),
        ]),
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard(this.c);
  final ChatController c;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final p = c.help!;
    final opts = [for (final o in (p['options'] as List? ?? const [])) Map<String, dynamic>.from(o as Map)];
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 14),
      child: Glass(
        pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KText('Kairo necesita tu ayuda', style: ts(17, w: FontWeight.w600, c: k.fg)),
          const SizedBox(height: 6),
          Text('${p['message']}', style: ts(15, c: k.ink2, h: 1.5)),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final o in opts) Btn('${o['label']}', kind: o['id'] == 'retry' ? BtnKind.primary : BtnKind.soft, onTap: () => c.answerHelp('${o['id']}')),
          ]),
        ]),
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.t, {this.onWhy});
  final String t;
  final VoidCallback? onWhy;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Row(children: [
        KIcon(KI.error, size: 18, color: k.bad),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: ts(14.5, c: k.fg))),
        if (onWhy != null) Btn('¿Por qué?', small: true, onTap: onWhy),
      ]),
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  @override
  void initState() {
    super.initState();
    if (motionOn) a.repeat(reverse: true);
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    // Una línea de luz que respira mientras la PC trabaja.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: AnimatedBuilder(
        animation: a,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 26 + 30 * Curves.easeInOut.transform(motionOn ? a.value : .5), child: const NowLine()),
          const SizedBox(width: 14),
          KText('Pensando', style: ts(15, c: k.mute)),
        ]),
      ),
    );
  }
}

/// Ideas para empezar. Cada vez que se abre un chat salen 4 distintas al azar.
const chatIdeas = [
  ('Sube el volumen al 40 %', KI.volume),
  ('¿Cuánto espacio libre tengo en el disco?', KI.disk),
  ('Abre Spotify y pon mi lista de favoritos', KI.playCircle),
  ('Crea una nota en el Escritorio con mis tareas de hoy', KI.note),
  ('Limpia mi PC y dime cuánto liberas', KI.trash),
  ('¿Qué programas están usando más memoria?', KI.gauge),
  ('Mide la velocidad de mi internet', KI.globe),
  ('Recuérdame en 30 minutos revisar el correo', KI.clock),
  ('Activa el modo concentración 25 minutos', KI.eye),
  ('¿Qué tiempo hace hoy?', KI.globe),
  ('Ordena mi carpeta de Descargas', KI.folder),
  ('Busca los archivos más grandes que tengo', KI.search),
  ('¿Qué canción está sonando?', KI.playCircle),
  ('Enséñame la letra de esta canción', KI.note),
  ('Bloquea la PC', KI.lock),
  ('¿Qué tengo pendiente esta semana?', KI.calendar),
  ('Cuando llegue un PDF a Descargas, avísame', KI.bell),
  ('¿Qué programas tienen actualización?', KI.update),
  ('¿Cuánto he usado la PC esta semana?', KI.gauge),
  ('Resume el último PDF de mis Descargas', KI.note),
  ('Baja solo el volumen de Discord', KI.volume),
  ('¿Qué arranca junto con Windows?', KI.bolt),
  ('Explícame algo curioso en dos frases', KI.sparkle),
  ('Ayúdame a escribir un mensaje formal', KI.pencil),
];

class _Hello extends StatefulWidget {
  const _Hello({required this.compact, required this.onPick});
  final bool compact;
  final ValueChanged<String> onPick;
  @override
  State<_Hello> createState() => _HelloState();
}

class _HelloState extends State<_Hello> {
  late final ideas = ([...chatIdeas]..shuffle()).take(4).toList();

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return ListView(padding: EdgeInsets.fromLTRB(widget.compact ? 24 : 0, 8, widget.compact ? 24 : 0, 24), children: [
      KText('¿Qué hacemos?', style: display(context, 26)),
      const SizedBox(height: 14),
      for (final (n, i) in ideas.indexed)
        RowTap(
          onTap: () => widget.onPick(i.$1),
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: n == 3 ? Colors.transparent : k.line))),
            child: Row(children: [KIcon(i.$2, size: 20, color: k.mute), const SizedBox(width: 16), Expanded(child: Text(i.$1, style: ts(15.5, c: k.fg)))]),
          ),
        ),
    ]);
  }
}

/// Miniatura de una captura de pantalla (solo en directo; no se guarda en el historial). Clic para ampliar.
class _Thumb extends StatelessWidget {
  const _Thumb(this.b64);
  final String b64;
  @override
  Widget build(BuildContext context) {
    final Uint8List bytes;
    try {
      bytes = base64Decode(b64);
    } catch (_) {
      return const SizedBox.shrink();
    }
    final k = K.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(24),
            child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes, gaplessPlayback: true)),
          ),
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.zoomIn,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 160, maxWidth: 280),
              decoration: BoxDecoration(border: Border.all(color: k.q2)),
              child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
        ),
      ),
    );
  }
}
