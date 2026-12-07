import 'dart:async';
import 'dart:io';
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
  String heard = '', state = 'Pulsa para hablar';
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
        state = done ? 'Enviando…' : 'Escuchando…';
      });
      if (done && t.trim().isNotEmpty) _send(t.trim());
    });
    if (!ok) setState(() => state = 'Micrófono no disponible');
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
      setState(() => state = 'Necesita confirmación en pantalla');
      Voice.instance.say('Necesito tu confirmación en pantalla: ${c.confirm!['summary']}');
    }
    if (!c.busy && c.msgs.length > _seen) {
      final news = c.msgs.sublist(_seen);
      _seen = c.msgs.length;
      final reply = news.where((m) => m['role'] == 'model').map((m) => '${m['text']}').join(' ');
      final err = c.err;
      setState(() => state = 'Pulsa para hablar');
      Voice.instance.say(reply.isNotEmpty ? reply : (err ?? 'Hecho'));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final c = chat;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(backgroundColor: k.bg, surfaceTintColor: Colors.transparent, title: KText('Manos libres', style: display(context, 18))),
      body: SafeArea(
        child: Column(children: [
          const Spacer(),
          ValueListenableBuilder<bool>(
            valueListenable: Voice.instance.listening,
            builder: (_, on, __) => GestureDetector(
              onTap: on ? Voice.instance.stop : _talk,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: on ? 190 : 170,
                height: on ? 190 : 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? k.accent : k.s1,
                  border: Border.all(color: k.accent, width: 2),
                  boxShadow: [if (on) BoxShadow(color: k.accent.withValues(alpha: .5), blurRadius: 40)],
                ),
                child: KIcon(on ? KI.stop : KI.mic, size: 64, color: on ? Colors.white : k.accent),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(state, style: display(context, 20)),
          const SizedBox(height: 12),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: Text(heard, textAlign: TextAlign.center, style: dim(context, 16))),
          const Spacer(),
          if (c != null && c.confirm != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: Btn('Rechazar', kind: BtnKind.ghost, wide: true, onTap: () => c.answerConfirm(false))),
                const SizedBox(width: 10),
                Expanded(
                    child: Btn('Permitir', kind: BtnKind.primary, wide: true, onTap: () async {
                  if (await Guard.instance.verify(context, 'Aprobar: ${c.confirm?['summary']}')) c.answerConfirm(true);
                })),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: ValueListenableBuilder<bool>(
              valueListenable: Voice.instance.speaking,
              builder: (_, sp, __) => sp ? Btn('Callar', icon: KI.stop, onTap: Voice.instance.shutUp) : const SizedBox(height: 40),
            ),
          ),
        ]),
      ),
    );
  }
}
