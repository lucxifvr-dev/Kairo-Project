import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../net/pairing.dart' show b64url, randomBytes;
import 'app.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'chat.dart' show sizeText;
import 'day.dart' show askText;
import 'now_playing.dart' show MoonPainter;
import 'phone_tools.dart';
import 'settings.dart' show PhoneRow, phonePage;

/// Ver la pantalla de la PC y usar ratón/teclado desde el móvil (touchpad virtual).
class RemoteScreen extends StatefulWidget {
  const RemoteScreen(this.s, {super.key});
  final Session s;
  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  Uint8List? img;
  String? err;
  bool live = true;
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
          ? 'Falta dar permiso en la PC: Ajustes, Seguridad.'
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

  /// Teclado: lo que escribas va a la PC, con las teclas especiales a mano.
  Future<void> _keys() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: text,
              autofocus: true,
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(hintText: tr('Escribe en la PC')),
              onSubmitted: (t) {
                if (t.isNotEmpty) _in({'kind': 'text', 'text': t});
                text.clear();
              },
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in const [('enter', 'Intro'), ('backspace', 'Borrar'), ('escape', 'Esc'), ('tab', 'Tab'), ('left', '←'), ('up', '↑'), ('down', '↓'), ('right', '→'), ('playpause', 'Pausa'), ('voldown', 'Vol −'), ('volup', 'Vol +')])
                Btn(e.$2, small: true, onTap: () => _in({'kind': 'key', 'key': e.$1})),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget b(String t, VoidCallback f) => Expanded(
          child: Press(child: GestureDetector(onTap: f, child: Glass(radius: 18, height: 54, child: Center(child: KText(t, style: ts(15, w: FontWeight.w500, c: k.fg)))))),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(14, MediaQuery.paddingOf(context).top + 14, 14, 92 + MediaQuery.paddingOf(context).bottom),
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 214,
            width: double.infinity,
            child: Stack(fit: StackFit.expand, children: [
              if (img == null) const CustomPaint(painter: MoonPainter()) else ColoredBox(color: Colors.black, child: InteractiveViewer(maxScale: 5, child: Image.memory(img!, gaplessPlayback: true, fit: BoxFit.contain))),
              if (err != null)
                Container(
                  color: const Color(0xB3020408),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(err!, textAlign: TextAlign.center, style: ts(14.5, c: Colors.white)),
                    const SizedBox(height: 12),
                    Btn('Probar otra vez', small: true, onTap: () {
                      live = true;
                      _frame();
                    }),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Un dedo mueve el ratón; dos dedos desplazan la página.
            onScaleUpdate: (d) => d.pointerCount > 1 ? _scroll(d.focalPointDelta.dy) : _move(d.focalPointDelta),
            onTap: () => _in({'kind': 'click'}),
            onDoubleTap: () => _in({'kind': 'click', 'double': true}),
            onLongPress: () => _in({'kind': 'click', 'right': true}),
            child: Glass(
              radius: 30,
              child: Center(child: Text(tr('Desliza para mover el ratón\nToca para hacer clic'), textAlign: TextAlign.center, style: ts(15, c: k.mute))),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          b('Izquierdo', () => _in({'kind': 'click'})),
          const SizedBox(width: 10),
          b('Derecho', () => _in({'kind': 'click', 'right': true})),
          const SizedBox(width: 10),
          b('Teclado', _keys),
        ]),
      ]),
    );
  }

  double _sc = 0;
  void _scroll(double dy) {
    _sc += dy;
    if (_sc.abs() < 14) return;
    _in({'kind': 'scroll', 'dy': _sc > 0 ? -120 : 120});
    _sc = 0;
  }
}

/// Archivos y portapapeles entre el móvil y la PC.
class FilesPage extends StatefulWidget {
  const FilesPage(this.s, {super.key});
  final Session s;
  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  String folder = 'downloads';
  List<Map<String, dynamic>> items = [];
  double? progress;
  String status = '';
  bool open = false;

  @override
  void initState() {
    super.initState();
    _list();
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

  Future<void> _clipHistory() async {
    if (!await Guard.instance.verify(context, 'Ver el historial del portapapeles de la PC')) return;
    try {
      final r = await widget.s.client.q('clip_history');
      final items = ((r['items'] as List?) ?? const []).cast<Map>();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => items.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Text(tr('Todavía no has copiado nada en la PC.'), style: dim(ctx, 13)))
            : ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                for (final it in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${it['text']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: body(ctx, 13)),
                    subtitle: Text(_hm(it['ts']), style: mono(ctx, 10.5, col: K.of(ctx).mute)),
                    trailing: const Icon(Icons.copy_rounded, size: 18),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: '${it['text']}'));
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) toast(context, 'Copiado en el móvil');
                    },
                  ),
              ]),
      );
    } catch (_) {
      if (mounted) toast(context, 'No se pudo leer el historial');
    }
  }

  static String _hm(Object? ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts is int ? ts : 0);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _shot() async {
    if (!await Guard.instance.verify(context, 'Hacer una captura de la pantalla de la PC')) return;
    try {
      final r = await widget.s.client.q('screenshot');
      final bytes = base64Decode('${r['image']}');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            InteractiveViewer(maxScale: 5, child: Image.memory(bytes)),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Btn('Cerrar', onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: 10),
                Btn(
                  'Compartir',
                  kind: BtnKind.primary,
                  onTap: () async {
                    final d = await getTemporaryDirectory();
                    final f = File('${d.path}/kairo_captura_${DateTime.now().millisecondsSinceEpoch}.jpg');
                    await f.writeAsBytes(bytes);
                    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
                  },
                ),
              ]),
            ),
          ]),
        ),
      );
    } catch (_) {
      if (mounted) toast(context, 'No se pudo hacer la captura (la PC debe ser Windows y estar desbloqueada)');
    }
  }

  /// Copiar un texto en el portapapeles de la PC.
  Future<void> _toClip() async {
    final v = await askText(context, 'Copiar en la PC', hint: 'El texto que quieras pegar allí', ok: 'Copiar', lines: 4, max: 5000);
    if (v == null || v.isEmpty) return;
    try {
      await widget.s.client.call('clip_set', {'text': v});
      if (mounted) toast(context, 'Ya puedes pegarlo en la PC');
    } catch (_) {
      if (mounted) toast(context, 'No se pudo copiar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final files = items.where((x) => x['type'] == 'file').take(60).toList();
    Widget g(String t, List<Widget> l) => Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.only(left: 18, bottom: 9), child: KText(t, style: label(context))),
            Glass(radius: 20, pad: const EdgeInsets.symmetric(horizontal: 18), child: Column(children: l)),
          ]),
        );
    return phonePage(
      context,
      'Archivos',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (progress != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(status, style: ts(14, c: k.mute)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress, minHeight: 6, borderRadius: BorderRadius.circular(3)),
            ]),
          ),
        g('Del móvil a la PC', [
          PhoneRow(KI.image, 'Hacer una foto', sub: 'Se abre en la PC', plain: true, onTap: () => photoToPc(context, widget.s)),
          PhoneRow(KI.scan, 'Escanear un documento', sub: 'Varias páginas en un PDF', plain: true, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ScanDocPage(widget.s)))),
          PhoneRow(KI.folder, 'Elegir archivos', sub: 'Hasta 100 MB', plain: true, onTap: () => progress == null ? _send() : null),
          PhoneRow(KI.upload, 'Copiar un texto', plain: true, last: true, onTap: _toClip),
        ]),
        g('De la PC al móvil', [
          PhoneRow(KI.clip, 'Lo último que copiaste', plain: true, onTap: _clipHistory),
          PhoneRow(KI.frame, 'Captura de la pantalla', plain: true, onTap: _shot),
          PhoneRow(KI.download, 'Descargas', plain: true, last: !open, onTap: () => setState(() => open = !open)),
          if (open) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Seg<String>(const [('downloads', 'Descargas'), ('documents', 'Documentos'), ('desktop', 'Escritorio')], folder, (v) {
                setState(() => folder = v);
                _list();
              }),
            ),
            if (files.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: KText('No hay archivos aquí', style: ts(14, c: k.mute))),
            for (final it in files) SettingRow('${it['name']}', sub: sizeText(((it['kb'] as num?) ?? 0) * 1024), onTap: progress == null ? () => _get('${it['name']}') : null),
          ],
        ]),
      ]),
    );
  }
}

/// Envía un archivo local del móvil a Descargas\Kairo de la PC (usado por «Compartir con Kairo»).
Future<bool> uploadPath(Session s, String path, {void Function(double)? onProgress}) async =>
    await uploadFile(s, path, onProgress: onProgress) != null;

/// Sube un archivo a Descargas/Kairo de la PC y devuelve dónde quedó (o null si falló).
Future<String?> uploadFile(Session s, String path, {String? name, void Function(double)? onProgress}) async {
  final f = File(path);
  if (!await f.exists()) return null;
  final size = await f.length();
  if (size > 100 * 1024 * 1024) return null;
  final up = b64url(randomBytes(12));
  const chunk = 32 * 1024;
  final total = (size / chunk).ceil().clamp(1, 1 << 30);
  final raf = await f.open();
  try {
    String? dest;
    for (var i = 0; i < total; i++) {
      final data = await raf.read(chunk);
      final r = await s.client.q('file_put', {'uploadId': up, 'name': name ?? path.split(RegExp(r'[\\/]')).last, 'idx': i, 'total': total, 'data': base64Encode(data)});
      if (r['path'] != null) dest = '${r['path']}';
      onProgress?.call((i + 1) / total);
    }
    return dest;
  } catch (_) {
    return null;
  } finally {
    await raf.close();
  }
}
