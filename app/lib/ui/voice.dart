import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'app.dart';
import 'chat.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Dictado (reconocimiento del propio Android, gratis) y lectura en voz alta (voces del sistema).
class Voice {
  Voice._();
  static final instance = Voice._();
  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool _sttReady = false, _ttsReady = false;
  final listening = ValueNotifier<bool>(false);
  final speaking = ValueNotifier<bool>(false);

  bool get canDictate => Platform.isAndroid;

  Future<bool> _initStt() async {
    if (_sttReady) return true;
    try {
      _sttReady = await _stt.initialize(onStatus: (s) => listening.value = s == 'listening', onError: (_) => listening.value = false);
    } catch (_) {
      _sttReady = false;
    }
    return _sttReady;
  }

  /// Escucha y devuelve el texto parcial y final. Devuelve false si no hay micrófono o permiso.
  Future<bool> listen(void Function(String text, bool done) on) async {
    if (!await _initStt()) return false;
    await _stt.listen(
      onResult: (r) => on(r.recognizedWords, r.finalResult),
      localeId: 'es_ES',
      listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation),
      pauseFor: const Duration(seconds: 3),
      listenFor: const Duration(seconds: 60),
    );
    return true;
  }

  Future<void> stop() => _stt.stop();

  Future<void> say(String text) async {
    if (!_ttsReady) {
      try {
        await _tts.setLanguage('es-ES');
        await _tts.setSpeechRate(Platform.isAndroid ? .5 : .55);
        await _tts.awaitSpeakCompletion(true);
        _tts.setCompletionHandler(() => speaking.value = false);
        _ttsReady = true;
      } catch (_) {}
    }
    final clean = text.replaceAll(RegExp(r'[*`#_>|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    speaking.value = true;
    try {
      await _tts.speak(clean.length > 1200 ? '${clean.substring(0, 1200)}…' : clean);
    } catch (_) {}
    speaking.value = false;
  }

  Future<void> shutUp() async {
    await _tts.stop();
    speaking.value = false;
  }
}

/// Botón de micrófono para la caja de escritura.
class MicButton extends StatelessWidget {
  const MicButton({super.key, required this.onText});
  final void Function(String text, bool done) onText;
  @override
  Widget build(BuildContext context) {
    final v = Voice.instance;
    if (!v.canDictate) return const SizedBox.shrink();
    final k = K.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: v.listening,
      builder: (_, on, __) => IconB(on ? KI.stop : KI.mic, tip: on ? 'Dejar de escuchar' : 'Dictar', color: on ? k.accent : null, onTap: () async {
        if (on) return v.stop();
        if (!await v.listen(onText) && context.mounted) toast(context, 'Micrófono no disponible: revisa el permiso en los ajustes del teléfono');
      }),
    );
  }
}

/// Modo coche / manos libres: escucha, envía a la PC y lee la respuesta en voz alta.
class CarModePage extends StatefulWidget {
  const CarModePage(this.s, {super.key});
  final Session s;
  @override
  State<CarModePage> createState() => _CarModePageState();
}

class _CarModePageState extends State<CarModePage> {
  ChatController? chat;
  String heard = '', state = 'Toca para hablar';
  int _seen = 0;

  @override
  void dispose() {
    chat?.removeListener(_onChat);
    chat?.dispose();
    Voice.instance.stop();
    Voice.instance.shutUp();
    super.dispose();
  }

  Future<void> _talk() async {
    if (!widget.s.online) {
      setState(() => state = 'La PC no está conectada');
      await Voice.instance.say('La PC no está conectada');
      return;
    }
    await Voice.instance.shutUp();
    final ok = await Voice.instance.listen((t, done) {
      setState(() {
        heard = t;
        state = done ? 'Se lo digo a tu PC' : 'Te escucho. Contesto en voz alta.';
      });
      if (done && t.trim().isNotEmpty) _send(t.trim());
    });
    if (!ok) setState(() => state = 'No puedo usar el micrófono');
  }

  Future<void> _send(String t) async {
    if (chat == null) {
      final id = await widget.s.newChat();
      if (id == null) return;
      chat = ChatController(widget.s.client, id, onChanged: widget.s.refresh);
      chat!.addListener(_onChat);
      await chat!.load();
      _seen = chat!.msgs.length;
    }
    chat!.send(t);
    _seen = chat!.msgs.length;
  }

  void _onChat() {
    final c = chat!;
    if (c.confirm != null) {
      setState(() => state = 'Necesito tu permiso');
      Voice.instance.say('Necesito tu confirmación en pantalla: ${c.confirm!['summary']}');
    }
    if (!c.busy && c.msgs.length > _seen) {
      final news = c.msgs.sublist(_seen);
      _seen = c.msgs.length;
      final reply = news.where((m) => m['role'] == 'model').map((m) => '${m['text']}').join(' ');
      final err = c.err;
      setState(() => state = 'Toca para hablar');
      Voice.instance.say(reply.isNotEmpty ? reply : (err ?? 'Hecho'));
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _talk());
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context), c = chat;
    final reply = c == null ? '' : (c.streaming.isNotEmpty ? c.streaming : '');
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Voice.instance.listening.value ? Voice.instance.stop() : _talk(),
        child: LayoutBuilder(builder: (context, b) {
          final n = (b.maxHeight * .543).roundToDouble();
          return Stack(children: [
            Positioned(
              left: 30,
              right: 30,
              bottom: b.maxHeight - n + 90,
              height: n - 180,
              child: Align(
                alignment: const Alignment(-1, -.2),
                child: Text(tr(heard.isEmpty ? tr('Dime') : heard), maxLines: 7, overflow: TextOverflow.ellipsis, style: ts(30, w: FontWeight.w600, c: heard.isEmpty ? k.mute : k.fg, h: 1.25, ls: -.9)),
              ),
            ),
            Positioned(left: 0, right: 0, top: n - 1, child: const NowLine(opacity: .55)),
            Positioned(
              left: 0,
              right: 0,
              top: n - 63,
              height: 126,
              child: ValueListenableBuilder<bool>(
                valueListenable: Voice.instance.listening,
                builder: (_, on, __) => ValueListenableBuilder<bool>(valueListenable: Voice.instance.speaking, builder: (_, sp, __) => VoiceBars(on: on || sp)),
              ),
            ),
            Positioned(
              left: 30,
              right: 30,
              top: n + 121,
              child: Text(reply.isNotEmpty ? reply : tr(state), textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(15.5, c: k.mute)),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 56,
              child: c != null && c.confirm != null
                  ? Column(children: [
                      Text('${c.confirm!['summary']}', textAlign: TextAlign.center, style: ts(17, w: FontWeight.w600, c: k.fg)),
                      const SizedBox(height: 16),
                      Btn(confirmWords(c.confirm!).$1, kind: BtnKind.primary, wide: true, height: 52, size: 16.5, onTap: () async {
                        if (await Guard.instance.verify(context, 'Aprobar: ${c.confirm?['summary']}')) c.answerConfirm(true);
                      }),
                      const SizedBox(height: 10),
                      Btn(confirmWords(c.confirm!).$2, wide: true, height: 52, size: 16.5, onTap: () => c.answerConfirm(false)),
                    ])
                  : Center(child: IconB(KI.close, tip: 'Terminar', size: 68, iconSize: 28, fill: true, color: k.fg, onTap: () => Navigator.pop(context))),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Barras de voz sobre la línea: quietas en reposo, vivas mientras se habla.
class VoiceBars extends StatefulWidget {
  const VoiceBars({super.key, required this.on});
  final bool on;
  @override
  State<VoiceBars> createState() => _VoiceBarsState();
}

class _VoiceBarsState extends State<VoiceBars> with SingleTickerProviderStateMixin {
  static const _h = [16, 30, 58, 94, 70, 118, 88, 52, 98, 64, 34, 22, 12];
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  void _sync() => widget.on && motionOn ? a.repeat() : a.stop();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceBars o) {
    super.didUpdateWidget(o);
    _sync();
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final (i, h) in _h.indexed)
          AnimatedContainer(
            duration: Duration(milliseconds: a.isAnimating ? 0 : 250),
            width: 7,
            height: !widget.on ? 7 : h * (.62 + .38 * math.sin(2 * math.pi * (a.value * const [2, 3, 1, 2, 3][i % 5]) + i * .9)).clamp(.12, 1),
            margin: const EdgeInsets.symmetric(horizontal: 3.5),
            decoration: BoxDecoration(color: k.accent, borderRadius: BorderRadius.circular(4)),
          ),
      ]),
    );
  }
}
