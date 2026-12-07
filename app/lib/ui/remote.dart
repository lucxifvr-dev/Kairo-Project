import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../net/pairing.dart' show b64url, randomBytes;
import 'app.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Ver la pantalla de la PC y usar ratón/teclado desde el móvil (touchpad virtual).
class RemoteScreenPage extends StatefulWidget {
  const RemoteScreenPage(this.s, {super.key});
  final Session s;
  @override
  State<RemoteScreenPage> createState() => _RemoteScreenPageState();
}

class _RemoteScreenPageState extends State<RemoteScreenPage> {
  Uint8List? img;
  String? err;
  bool live = true, pad = true;
  Timer? _t;
  final text = TextEditingController();
  Offset _acc = Offset.zero;
  DateTime _lastMove = DateTime(2000);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _frame();
    _t = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (live) _frame();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    text.dispose();
    super.dispose();
  }

  Future<void> _frame() async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await widget.s.client.q('screen_view', {'width': 1100, 'force': img == null});
      if (r['same'] != true) img = base64Decode('${r['image']}');
      err = null;
    } catch (e) {
      err = '$e'.contains('remote_off')
          ? 'El control remoto está desactivado. Actívalo en la PC: Ajustes › Seguridad › Control remoto avanzado.'
          : 'No se pudo obtener la pantalla';
      live = false;
    }
    _busy = false;
    if (mounted) setState(() {});
  }

  Future<void> _in(Map<String, Object?> p) async {
    try {
      await widget.s.client.call('input', p);
    } catch (_) {}
  }

  void _move(Offset d) {
    // Agrupa los movimientos (máx. ~30 envíos/s) y acelera los gestos rápidos.
    _acc += d * 1.8;
    if (DateTime.now().difference(_lastMove).inMilliseconds < 33) return;
    _lastMove = DateTime.now();
    final m = _acc;
    _acc = Offset.zero;
    _in({'kind': 'move', 'dx': m.dx.round(), 'dy': m.dy.round()});
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: k.bg,
        surfaceTintColor: Colors.transparent,
        title: KText('Pantalla de la PC', style: display(context, 17)),
        actions: [
          IconB(live ? KI.pauseCircle : KI.playCircle, tip: live ? 'Pausar vista' : 'Reanudar vista', onTap: () => setState(() => live = !live)),
          IconB(KI.refresh, tip: 'Actualizar', onTap: _frame),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: err != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(err!, textAlign: TextAlign.center, style: body(context, 14, col: Colors.white))))
              : img == null
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : InteractiveViewer(maxScale: 5, child: Center(child: Image.memory(img!, gaplessPlayback: true))),
        ),
        Container(
          color: k.bg,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: SafeArea(
            top: false,
            child: Column(children: [
              if (pad)
                GestureDetector(
                  onPanUpdate: (d) => _move(d.delta),
                  onTap: () => _in({'kind': 'click'}),
                  onDoubleTap: () => _in({'kind': 'click', 'double': true}),
                  onLongPress: () => _in({'kind': 'click', 'right': true}),
                  child: Container(
                    height: 150,
                    decoration: BoxDecoration(color: k.s1, borderRadius: BorderRadius.circular(16), border: Border.all(color: k.line2)),
                    child: Center(child: KText('Touchpad · toque = clic · doble = doble clic · mantener = clic derecho', textAlign: TextAlign.center, style: dim(context, 11.5))),
                  ),
                ),
              const SizedBox(height: 8),
              Row(children: [
                IconB(KI.chevronUp, tip: 'Desplazar arriba', onTap: () => _in({'kind': 'scroll', 'dy': -240})),
                IconB(KI.chevronDown, tip: 'Desplazar abajo', onTap: () => _in({'kind': 'scroll', 'dy': 240})),
                Expanded(
                  child: TextField(
                    controller: text,
                    style: body(context, 13.5),
                    decoration: InputDecoration(hintText: tr('Escribir en la PC…')),
                    onSubmitted: (t) {
                      if (t.isNotEmpty) _in({'kind': 'text', 'text': t});
                      text.clear();
                    },
                  ),
                ),
                IconB(KI.arrowUp, tip: 'Enviar texto', onTap: () {
                  if (text.text.isNotEmpty) _in({'kind': 'text', 'text': text.text});
                  text.clear();
                }),
              ]),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final e in const [
                    ('enter', 'Enter'), ('escape', 'Esc'), ('backspace', '⌫'), ('tab', 'Tab'), ('left', '←'), ('up', '↑'), ('down', '↓'), ('right', '→'),
                    ('playpause', '⏯'), ('voldown', 'Vol −'), ('volup', 'Vol +'),
                  ])
                    Padding(padding: const EdgeInsets.only(right: 6), child: Btn(e.$2, small: true, onTap: () => _in({'kind': 'key', 'key': e.$1}))),
                  Btn(pad ? 'Ocultar touchpad' : 'Touchpad', small: true, kind: BtnKind.ghost, onTap: () => setState(() => pad = !pad)),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Archivos y portapapeles entre el móvil y la PC.
class TransferPage extends StatefulWidget {
  const TransferPage(this.s, {super.key});
  final Session s;
  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  String folder = 'downloads';
  List<Map<String, dynamic>> items = [];
  double? progress;
  String status = '';
  final clip = TextEditingController();

  @override
  void initState() {
    super.initState();
    _list();
  }

  @override
  void dispose() {
    clip.dispose();
    super.dispose();
  }

  Future<void> _list() async {
    try {
      final r = await widget.s.client.q('file_list', {'path': folder});
      items = [for (final x in (r['items'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    } catch (_) {
      items = [];
    }
    if (mounted) setState(() {});
  }

  /// Envía archivos del móvil a Descargas\Kairo de la PC, en trozos de 32 KB.
  Future<void> _send() async {
    final res = await FilePicker.pickFiles();
    for (final f in res) {
      final size = await f.xFile.length();
      if (size > 100 * 1024 * 1024) {
        if (mounted) toast(context, '${f.name}: máximo 100 MB');
        continue;
      }
      final stream = f.xFile.openRead();
      final up = b64url(randomBytes(12));
      const chunk = 32 * 1024;
      final total = (size / chunk).ceil().clamp(1, 1 << 30);
      var idx = 0;
      final buf = BytesBuilder(copy: false);
      setState(() {
        progress = 0;
        status = 'Enviando ${f.name}…';
      });
      try {
        Future<void> flush(Uint8List data) async {
          await widget.s.client.call('file_put', {'uploadId': up, 'name': f.name, 'idx': idx, 'total': total, 'data': base64Encode(data)});
          idx++;
          if (mounted) setState(() => progress = idx / total);
        }

        await for (final part in stream) {
          buf.add(part);
          while (buf.length >= chunk) {
            final all = buf.takeBytes();
            await flush(Uint8List.sublistView(all, 0, chunk));
            buf.add(Uint8List.sublistView(all, chunk));
          }
        }
        if (buf.length > 0 || idx == 0) await flush(buf.takeBytes());
        if (mounted) toast(context, '✓ ${f.name} enviado a Descargas\\Kairo');
      } catch (_) {
        if (mounted) toast(context, 'Falló el envío de ${f.name}');
      }
    }
    setState(() {
      progress = null;
      status = '';
    });
  }

  /// Descarga un archivo de la PC al móvil y abre el menú para guardarlo o compartirlo.
  Future<void> _get(String name) async {
    final path = '$folder/$name';
    setState(() {
      progress = 0;
      status = 'Descargando $name…';
    });
    try {
      final dir = await getApplicationDocumentsDirectory();
      final out = File('${dir.path}/$name');
      final sink = out.openWrite();
      var off = 0, size = 1;
      while (off < size) {
        final r = await widget.s.client.q('file_get', {'path': path, 'offset': off});
        size = (r['size'] as num).toInt();
        final b = base64Decode('${r['data']}');
        if (b.isEmpty) break;
        sink.add(b);
        off += b.length;
        if (mounted) setState(() => progress = off / size);
      }
      await sink.close();
      await SharePlus.instance.share(ShareParams(files: [XFile(out.path)], text: name));
    } catch (e) {
      if (mounted) toast(context, '$e'.contains('too_big') ? 'Máximo 100 MB' : 'No se pudo descargar');
    }
    if (mounted) {
      setState(() {
        progress = null;
        status = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Scaffold(
      appBar: AppBar(backgroundColor: k.bg, surfaceTintColor: Colors.transparent, title: KText('Archivos y portapapeles', style: display(context, 17))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (progress != null) ...[
          Text(status, style: dim(context, 12.5)),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: progress, minHeight: 4, borderRadius: BorderRadius.circular(2)),
          const SizedBox(height: 14),
        ],
        Section('Portapapeles', [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: clip, minLines: 2, maxLines: 5, maxLength: 5000, decoration: InputDecoration(hintText: tr('Texto para copiar en la PC'))),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Btn('Copiar en la PC', icon: KI.upload, small: true, kind: BtnKind.primary, onTap: () async {
                    if (clip.text.isEmpty) return;
                    try {
                      await widget.s.client.call('clip_set', {'text': clip.text});
                      if (context.mounted) toast(context, 'Copiado en el portapapeles de la PC');
                    } catch (_) {}
                  }),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Btn('Traer de la PC', icon: KI.download, small: true, onTap: () async {
                    if (!await Guard.instance.verify(context, 'Leer el portapapeles de la PC')) return;
                    try {
                      final r = await widget.s.client.q('clip_get');
                      clip.text = '${r['text']}';
                      if (context.mounted) toast(context, clip.text.isEmpty ? 'El portapapeles de la PC está vacío' : 'Portapapeles recibido');
                    } catch (_) {}
                  }),
                ),
              ]),
            ]),
          ),
        ]),
        Section('Enviar a la PC', note: 'Se guardan en Descargas\\Kairo. Máx. 100 MB por archivo.', [
          SettingRow('Elegir archivos del móvil', icon: KI.upload, trailing: Btn('Elegir', kind: BtnKind.primary, small: true, onTap: progress == null ? _send : null)),
        ]),
        Section('Traer de la PC', [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Wrap(spacing: 6, children: [
              for (final f in const [('downloads', 'Descargas'), ('documents', 'Documentos'), ('desktop', 'Escritorio')])
                ChoiceChip(
                  label: Text(f.$2, style: body(context, 12)),
                  selected: folder == f.$1,
                  showCheckmark: false,
                  selectedColor: k.accentSoft,
                  onSelected: (_) {
                    folder = f.$1;
                    _list();
                  },
                ),
            ]),
          ),
          if (items.isEmpty) const Empty(KI.folder, 'Carpeta vacía o PC sin conexión'),
          for (final it in items.where((x) => x['type'] == 'file').take(60))
            SettingRow('${it['name']}', sub: '${it['kb']} KB', icon: KI.download, onTap: progress == null ? () => _get('${it['name']}') : null),
        ]),
      ]),
    );
  }
}

/// Envía un archivo local del móvil a Descargas\Kairo de la PC (usado por «Compartir con Kairo»).
Future<bool> uploadPath(Session s, String path, {void Function(double)? onProgress}) async {
  final f = File(path);
  if (!await f.exists()) return false;
  final size = await f.length();
  if (size > 100 * 1024 * 1024) return false;
  final up = b64url(randomBytes(12));
  const chunk = 32 * 1024;
  final total = (size / chunk).ceil().clamp(1, 1 << 30);
  final raf = await f.open();
  try {
    for (var i = 0; i < total; i++) {
      final data = await raf.read(chunk);
      await s.client.call('file_put', {'uploadId': up, 'name': path.split(RegExp(r'[\/]')).last, 'idx': i, 'total': total, 'data': base64Encode(data)});
      onProgress?.call((i + 1) / total);
    }
    return true;
  } catch (_) {
    return false;
  } finally {
    await raf.close();
  }
}
