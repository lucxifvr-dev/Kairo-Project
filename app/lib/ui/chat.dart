import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../net/client.dart';
import '../notify.dart';
import 'i18n.dart';
import 'icons.dart';
import 'guard.dart';
import '../prefs.dart';
import 'kit.dart';
import 'sfx.dart';
import 'voice.dart';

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

/// Lista de mensajes + tarjetas de confirmación / ayuda + caja de escritura.
class ChatView extends StatefulWidget {
  const ChatView(this.ctl, {super.key, this.maxWidth = 780, this.compact = false, this.enabled = true, this.disabledHint});
  final ChatController ctl;
  final double maxWidth;
  final bool compact, enabled;
  final String? disabledHint;
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final scroll = ScrollController();
  final text = TextEditingController();
  final focus = FocusNode();
  ChatController get c => widget.ctl;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  @override
  void didUpdateWidget(ChatView o) {
    super.didUpdateWidget(o);
    if (o.ctl != c) {
      o.ctl.removeListener(_changed);
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    scroll.dispose();
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  void _send() {
    if (!widget.enabled) return;
    c.send(text.text);
    text.clear();
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final hp = widget.compact ? 14.0 : 24.0;
    Widget center(Widget w) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: widget.maxWidth), child: w));
    final items = <Widget>[
      for (final m in c.msgs) _msg(context, m),
      if (c.streaming.isNotEmpty) _model(context, c.streaming, live: true),
      if (c.busy && c.streaming.isEmpty && c.confirm == null && c.help == null) const _Typing(),
      if (c.confirm != null) _ConfirmCard(c),
      if (c.help != null) _HelpCard(c),
      if (c.err != null) _ErrorLine(c.err!, onWhy: widget.enabled && !c.busy ? () => c.send('Explícame en lenguaje sencillo qué significa este error y cómo solucionarlo: ${c.err}') : null),
      if (!c.busy && c.usage.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 2, left: 2), child: Text(c.usage, style: mono(context, 10.5, col: k.mute))),
    ];
    return Column(children: [
      Expanded(
        child: c.loading
            ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
            : c.msgs.isEmpty && !c.busy
                ? _Hello(compact: widget.compact, onPick: (s) {
                    text.text = s;
                    focus.requestFocus();
                  })
                : SelectionArea(
                    child: ListView(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(hp, 20, hp, 12),
                      children: [for (final w in items) center(Padding(padding: const EdgeInsets.only(bottom: 14), child: Appear(child: w)))],
                    ),
                  ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(hp, 4, hp, widget.compact ? 10 : 18),
        child: center(_composer(context, k)),
      ),
    ]);
  }

  Widget _composer(BuildContext context, K k) {
    final can = widget.enabled;
    return Container(
      decoration: BoxDecoration(
        color: k.s1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: focus.hasFocus ? k.accent.withValues(alpha: .55) : k.line2),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: k.dark ? .35 : .06), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Focus(
            onFocusChange: (_) => setState(() {}),
            onKeyEvent: (n, e) {
              if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
                _send();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: text,
              focusNode: focus,
              enabled: can,
              minLines: 1,
              maxLines: 6,
              maxLength: 8000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              style: body(context, 14.5, h: 1.4),
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: can ? 'Escribe una orden o una pregunta…' : (widget.disabledHint ?? 'Sin conexión con la PC'),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ),
        if (!c.busy)
          MicButton(onText: (t, done) {
            text.text = t;
            text.selection = TextSelection.collapsed(offset: t.length);
          }),
        const SizedBox(width: 6),
        if (c.busy)
          _RoundBtn(icon: KI.stop, tip: 'Detener respuesta', color: k.fg, bg: k.s2, onTap: c.cancel)
        else
          ListenableBuilder(
            listenable: text,
            builder: (_, __) => _RoundBtn(
              icon: KI.arrowUp,
              tip: 'Enviar (Enter)',
              color: Colors.white,
              bg: k.accent,
              onTap: can && text.text.trim().isNotEmpty ? _send : null,
            ),
          ),
      ]),
    );
  }

  Widget _msg(BuildContext context, Map<String, dynamic> m) => switch (m['role']) {
        'user' => _user(context, '${m['text']}'),
        'action' => _ActionLine('${m['text']}', image: m['image'] as String?, onWhy: widget.enabled && '${m['text']}'.startsWith('✗') ? () => c.send('Explícame en lenguaje sencillo por qué falló esto y qué puedo hacer: ${m['text']}') : null),
        _ => _model(context, '${m['text']}'),
      };

  Widget _user(BuildContext context, String t) {
    final k = K.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth * .78),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            color: k.s2,
            border: Border.all(color: k.line),
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(5)),
          ),
          child: Text(t, style: body(context, 14.5, h: 1.45)),
        ),
      ),
    );
  }

  Widget _model(BuildContext context, String t, {bool live = false}) {
    final k = K.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: KLogo(20, key: ValueKey(live))),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RichBody(t + (live ? ' ▍' : ''), color: k.fg),
          if (!live)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(children: [
                IconB(KI.speaker, tip: 'Leer en voz alta', size: 26, onTap: () => Voice.instance.say(t)),
                IconB(KI.clip, tip: 'Copiar', size: 26, onTap: () {
                  Clipboard.setData(ClipboardData(text: t));
                  toast(context, 'Copiado');
                }),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.tip, required this.color, required this.bg, this.onTap});
  final KIconData icon;
  final String tip;
  final Color color, bg;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: onTap == null ? .35 : 1,
          child: Material(
            color: bg,
            shape: const CircleBorder(),
            child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: SizedBox(width: 38, height: 38, child: KIcon(icon, size: 20, color: color))),
          ),
        ),
      );
}

/// Texto de la IA con negritas, `código` y bloques ``` en monoespaciada.
class RichBody extends StatelessWidget {
  const RichBody(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final parts = text.split('```');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < parts.length; i++)
        if (i.isOdd)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: k.s2, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.line)),
            child: Text(parts[i].replaceFirst(RegExp(r'^[a-zA-Z0-9_+-]*\n'), '').trimRight(), style: mono(context, 12.5, col: k.fg)),
          )
        else if (parts[i].trim().isNotEmpty)
          Text.rich(TextSpan(children: _inline(context, _lists(parts[i].trim()))), style: body(context, 14.5, h: 1.6)),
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
        out.add(TextSpan(text: m.group(1), style: ts(14.5, w: FontWeight.w700, c: k.fg)));
      } else {
        out.add(TextSpan(text: m.group(2), style: mono(context, 13, col: k.accent).copyWith(backgroundColor: k.accentSoft)));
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
      '✓' => (KI.check, k.green, text.substring(1).trim()),
      '✗' => (KI.close, k.accent, text.substring(1).trim()),
      '⚠' => (KI.warning, k.amber, text.substring(1).trim()),
      '⏳' || '⏰' => (KI.clock, k.amber, text.substring(1).trim()),
      _ => (KI.bolt, k.dim, text),
    };
    return Padding(
      padding: const EdgeInsets.only(left: 32),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: col.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(9),
          border: Border(left: BorderSide(color: col, width: 2.5)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KIcon(icon, size: 15, color: col),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: mono(context, 12, col: k.fg.withValues(alpha: .85))),
              if (image != null) _Thumb(image!),
            ]),
          ),
          if (onWhy != null) TextButton(onPressed: onWhy, child: KText('¿Por qué?', style: ts(11.5, w: FontWeight.w600, c: k.accent))),
        ]),
      ),
    );
  }
}

class _ConfirmCard extends StatelessWidget {
  const _ConfirmCard(this.c);
  final ChatController c;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final p = c.confirm!;
    return Panel(
      border: k.amber.withValues(alpha: .5),
      color: k.amber.withValues(alpha: .06),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          KIcon(KI.shield, size: 18, color: k.amber),
          const SizedBox(width: 8),
          KText('CONFIRMACIÓN NECESARIA', style: ts(11, w: FontWeight.w700, c: k.amber, family: fMono, ls: 1)),
          const Spacer(),
          KText('${p['action']}', style: mono(context, 11)),
        ]),
        const SizedBox(height: 10),
        KText('${p['summary']}', style: body(context, 15, w: FontWeight.w600, h: 1.4)),
        const SizedBox(height: 4),
        KText('Aún no se ha ejecutado. Si no respondes en 2 minutos se cancela.', style: dim(context, 12.5)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Btn('Rechazar', kind: BtnKind.ghost, wide: true, onTap: () => c.answerConfirm(false))),
          const SizedBox(width: 10),
          Expanded(
              child: Btn('Permitir', icon: KI.check, kind: BtnKind.primary, wide: true, onTap: () async {
            if (await Guard.instance.verify(context, 'Aprobar: ${p['summary']}')) c.answerConfirm(true);
          })),
        ]),
      ]),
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
    return Panel(
      border: k.blue.withValues(alpha: .5),
      color: k.blue.withValues(alpha: .06),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          KIcon(KI.pauseCircle, size: 18, color: k.blue),
          const SizedBox(width: 8),
          KText('TAREA EN PAUSA · KAIRO PIDE AYUDA', style: ts(11, w: FontWeight.w700, c: k.blue, family: fMono, ls: 1)),
        ]),
        const SizedBox(height: 10),
        KText('${p['message']}', style: body(context, 14, h: 1.45)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opts)
            Btn('${o['label']}', small: true, kind: o['id'] == 'retry' ? BtnKind.primary : BtnKind.soft, onTap: () => c.answerHelp('${o['id']}')),
        ]),
      ]),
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
    return Panel(
      pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      color: k.accentSoft,
      border: k.accent.withValues(alpha: .35),
      child: Row(children: [
        KIcon(KI.error, size: 17, color: k.accent),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: body(context, 13, col: k.fg))),
        if (onWhy != null) TextButton(onPressed: onWhy, child: KText('¿Por qué?', style: ts(11.5, w: FontWeight.w600, c: k.accent))),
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
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Row(children: [
      AnimatedBuilder(
        animation: a,
        builder: (_, c) => Transform.scale(scale: Prefs.instance.reduceMotion ? 1 : 1 + .08 * math.sin(a.value * 2 * math.pi), child: c),
        child: const KLogo(20),
      ),
      const SizedBox(width: 12),
      AnimatedBuilder(
        animation: a,
        builder: (_, __) => Row(children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: k.accent.withValues(alpha: .25 + .75 * (((a.value * 3 - i) % 3) < 1 ? 1 - ((a.value * 3 - i) % 3) : 0)),
              ),
            ),
          const SizedBox(width: 6),
          KText('Pensando…', style: dim(context, 12.5)),
        ]),
      ),
    ]);
  }
}

class _Hello extends StatelessWidget {
  const _Hello({required this.compact, required this.onPick});
  final bool compact;
  final ValueChanged<String> onPick;
  static const _ideas = [
    ('Sube el volumen al 40 %', KI.volume),
    ('¿Cuánto espacio libre tengo en el disco?', KI.disk),
    ('Abre Spotify y pon mi lista de favoritos', KI.playCircle),
    ('Crea una nota en el Escritorio con mis tareas de hoy', KI.note),
  ];
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return BrandGlow(
      child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            KText('// listo para trabajar', style: mono(context, 12, col: k.accent)),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: '¿Qué hacemos '),
                TextSpan(text: 'hoy?', style: TextStyle(color: k.mute)),
              ]),
              style: display(context, compact ? 34 : 46),
            ),
            const SizedBox(height: 10),
            KText('Pide una acción en tu PC o haz cualquier pregunta. Las acciones delicadas siempre piden confirmación.',
                style: dim(context, 14.5)),
            const SizedBox(height: 22),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in _ideas.take(compact ? 3 : 4))
                Material(
                  color: k.s1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: k.line)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onPick(i.$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        KIcon(i.$2, size: 16, color: k.accent),
                        const SizedBox(width: 8),
                        Text(i.$1, style: body(context, 13)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
      ),
    );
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
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 160, maxWidth: 280),
              decoration: BoxDecoration(border: Border.all(color: k.line2)),
              child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
        ),
      ),
    );
  }
}
