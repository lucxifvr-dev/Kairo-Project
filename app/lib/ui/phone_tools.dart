import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'app.dart' show Session;
import 'icons.dart';
import 'i18n.dart';
import 'kit.dart';
import 'settings.dart' show phonePage;
import 'remote.dart' show uploadFile;
import 'voice.dart';

/// Mando de presentaciones: diapositiva siguiente/anterior, empezar, terminar y pantalla negra.
/// Los botones de volumen del móvil también pasan diapositivas.
class SlidesPage extends StatefulWidget {
  const SlidesPage(this.s, {super.key});
  final Session s;
  @override
  State<SlidesPage> createState() => _SlidesPageState();
}

class _SlidesPageState extends State<SlidesPage> {
  int n = 0;
  Future<void> _k(String key) async {
    HapticFeedback.lightImpact();
    try {
      await widget.s.client.q('slide', {'key': key});
      if (key == 'next') setState(() => n++);
      if (key == 'prev' && n > 0) setState(() => n--);
      if (key == 'start') setState(() => n = 0);
    } catch (_) {
      if (mounted) toast(context, 'La PC no respondió');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget big(String t, IconData i, String key, {bool primary = false}) => Expanded(
          child: Press(
            child: Material(
              color: primary ? k.sil : k.q,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _k(key),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(i, size: 54, color: primary ? k.onFill : k.fg),
                  const SizedBox(height: 8),
                  Text(t, style: body(context, 15, w: FontWeight.w600, col: primary ? k.onFill : k.fg)),
                ]),
              ),
            ),
          ),
        );
    return phonePage(context, 'Diapositivas', scroll: false, Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(tr('Abre la presentación en la PC y pulsa Empezar.'), style: dim(context, 13)),
          const SizedBox(height: 6),
          Text(tr('Vas por la ${n + 1}'), style: ts(13, c: k.mute)),
          const SizedBox(height: 14),
          Expanded(flex: 3, child: Row(children: [big('Anterior', Icons.chevron_left_rounded, 'prev'), const SizedBox(width: 12), big('Siguiente', Icons.chevron_right_rounded, 'next', primary: true)])),
          const SizedBox(height: 12),
          Expanded(
            flex: 1,
            child: Row(children: [
              big('Empezar', Icons.play_arrow_rounded, 'start'),
              const SizedBox(width: 12),
              big('Negro', Icons.dark_mode_rounded, 'black'),
              const SizedBox(width: 12),
              big('Terminar', Icons.stop_rounded, 'end'),
            ]),
          ),
        ]),
      )
    );
  }
}

/// Escanear un documento: fotos con la cámara → un PDF en Descargas/Kairo de la PC.
class ScanDocPage extends StatefulWidget {
  const ScanDocPage(this.s, {super.key});
  final Session s;
  @override
  State<ScanDocPage> createState() => _ScanDocPageState();
}

class _ScanDocPageState extends State<ScanDocPage> {
  final pages = <XFile>[];
  bool busy = false;
  double prog = 0;

  Future<void> _shot() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80, maxWidth: 2200);
    if (x != null) setState(() => pages.add(x));
  }

  Future<void> _send() async {
    setState(() => busy = true);
    try {
      final paths = <String>[];
      for (final (i, p) in pages.indexed) {
        final d = await uploadFile(widget.s, p.path, name: 'kairo_scan_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
            onProgress: (v) => setState(() => prog = (i + v) / pages.length));
        if (d == null) throw StateError('upload');
        paths.add(d);
      }
      final r = await widget.s.client.q('images_to_pdf', {'paths': paths});
      if (!mounted) return;
      toast(context, 'PDF guardado en la PC (${r['pages']} páginas)');
      Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, 'No se pudo enviar el documento');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return phonePage(context, 'Escanear', scroll: false, ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('Haz una foto de cada página con buena luz. Se juntan en un PDF en Descargas/Kairo de la PC.'), style: dim(context, 13)),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (i, p) in pages.indexed)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(15), child: Image.file(File(p.path), width: 96, height: 128, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 96, height: 128, color: k.s2, child: Center(child: Text('${i + 1}'))))),
              Positioned(right: 2, top: 2, child: IconB(KI.trash, tip: 'Quitar', size: 26, onTap: () => setState(() => pages.removeAt(i)))),
            ]),
        ]),
        const SizedBox(height: 16),
        if (busy) LinearProgressIndicator(value: prog, minHeight: 4, borderRadius: BorderRadius.circular(2)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Btn('Foto de una página', icon: KI.image, wide: true, onTap: busy || pages.length >= 40 ? null : _shot)),
          const SizedBox(width: 10),
          Expanded(child: Btn('Enviar PDF', icon: KI.upload, kind: BtnKind.primary, wide: true, busy: busy, onTap: pages.isEmpty ? null : _send)),
        ]),
      ])
    );
  }
}

/// Escanear un QR con el móvil: si es un enlace se abre en la PC; si es texto, se copia en el portapapeles de la PC.
class QrToPcPage extends StatefulWidget {
  const QrToPcPage(this.s, {super.key});
  final Session s;
  @override
  State<QrToPcPage> createState() => _QrToPcPageState();
}

class _QrToPcPageState extends State<QrToPcPage> {
  bool done = false;

  Future<void> _got(String v) async {
    if (done) return;
    done = true;
    HapticFeedback.mediumImpact();
    final url = RegExp(r'^https?://\S+$').hasMatch(v.trim());
    try {
      if (url) {
        await widget.s.client.q('action_run', {'name': 'open_url', 'args': {'url': v.trim()}});
      } else {
        await widget.s.client.call('clip_set', {'text': v.length > 5000 ? v.substring(0, 5000) : v});
      }
      if (!mounted) return;
      toast(context, url ? 'Abierto en la PC' : 'Texto copiado en la PC');
      Navigator.pop(context);
    } catch (_) {
      done = false;
      if (mounted) toast(context, 'No se pudo enviar a la PC');
    }
  }

  @override
  Widget build(BuildContext context) => phonePage(context, 'Leer un QR', scroll: false, Stack(children: [
          MobileScanner(onDetect: (c) {
            final v = c.barcodes.firstOrNull?.rawValue;
            if (v != null && v.isNotEmpty) _got(v);
          }),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Panel(child: Text(tr('Apunta a un código QR. Los enlaces se abren en la PC; el texto se copia en su portapapeles.'), style: dim(context, 13))),
          ),
        ])
      );
}

/// Hacer una foto (o elegirla) y abrirla al momento en la PC.
Future<void> photoToPc(BuildContext context, Session s, {bool camera = true}) async {
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, imageQuality: 90);
  if (x == null || !context.mounted) return;
  toast(context, 'Enviando a la PC…');
  final d = await uploadFile(s, x.path, name: 'Foto ${DateTime.now().millisecondsSinceEpoch}.jpg');
  if (d == null) {
    if (context.mounted) toast(context, 'No se pudo enviar la foto');
    return;
  }
  try {
    await s.client.q('open_received', {'path': d});
    if (context.mounted) toast(context, 'Foto abierta en la PC');
  } catch (_) {}
}

/// Nota por voz: dictas y se guarda como nota en la PC (o como tarea si empieza por «recuérdame»).
class VoiceNotePage extends StatefulWidget {
  const VoiceNotePage(this.s, {super.key});
  final Session s;
  @override
  State<VoiceNotePage> createState() => _VoiceNotePageState();
}

class _VoiceNotePageState extends State<VoiceNotePage> {
  final ctl = TextEditingController();
  bool listening = false;

  Future<void> _listen() async {
    if (listening) {
      await Voice.instance.stop();
      setState(() => listening = false);
      return;
    }
    final base = ctl.text.trim();
    final ok = await Voice.instance.listen((t, done) {
      if (!mounted) return;
      setState(() {
        ctl.text = base.isEmpty ? t : '$base $t';
        if (done) listening = false;
      });
    });
    if (!ok && mounted) toast(context, 'Sin micrófono o sin permiso');
    if (ok) setState(() => listening = true);
  }

  Future<void> _save() async {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    try {
      final low = t.toLowerCase();
      if (low.startsWith('recuérdame') || low.startsWith('recuerdame') || low.startsWith('tarea')) {
        await widget.s.client.call('task_add', {'text': t.replaceFirst(RegExp(r'^(recu[ée]rdame|tarea)[:,]?\s*', caseSensitive: false), '')});
        if (mounted) toast(context, 'Tarea guardada en la PC');
      } else {
        await widget.s.client.call('note_add', {'text': t.length > 1000 ? t.substring(0, 1000) : t});
        if (mounted) toast(context, 'Nota guardada en la PC');
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, 'No se pudo guardar');
    }
  }

  @override
  void dispose() {
    Voice.instance.stop();
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return phonePage(context, 'Nota de voz', scroll: false, Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(tr('Pulsa el micrófono y habla. Si empiezas con «recuérdame…» se guarda como tarea.'), style: dim(context, 13)),
          const SizedBox(height: 16),
          TextField(controller: ctl, minLines: 4, maxLines: 10, decoration: const InputDecoration(hintText: 'Lo que dictes aparece aquí')),
          const Spacer(),
          Press(
            child: GestureDetector(
              onTap: _listen,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: listening ? 110 : 96,
                height: listening ? 110 : 96,
                decoration: BoxDecoration(color: listening ? k.accent : k.q, shape: BoxShape.circle,
                    boxShadow: listening ? [BoxShadow(color: k.accent.withValues(alpha: .45), blurRadius: 30)] : const []),
                child: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, size: 46, color: listening ? k.onMet : k.fg),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Btn('Guardar', icon: KI.check, kind: BtnKind.primary, wide: true, onTap: _save),
        ]),
      )
    );
  }
}
