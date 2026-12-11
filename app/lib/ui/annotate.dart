import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:window_manager/legacy.dart' show windowManager;
import 'app.dart' show Session;
import 'icons.dart';
import 'kit.dart';
import '../app_paths.dart' show userHome;

/// Captura anotada: se hace una captura de la pantalla y se dibuja encima (lápiz y rectángulos).
/// Se guarda en Imágenes/Kairo y se puede copiar para pegarla en cualquier sitio.
Future<void> openAnnotate(BuildContext context, Session s) async {
  try {
    // Kairo se aparta un momento para que la captura muestre lo que hay detrás.
    await windowManager.hide();
    await Future<void>.delayed(const Duration(milliseconds: 450));
    late final Map<String, dynamic> r;
    try {
      r = await s.client.q('screenshot');
    } finally {
      await windowManager.show();
      await windowManager.focus();
    }
    final bytes = base64Decode('${r['image']}');
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnnotatePage(bytes)));
  } catch (_) {
    if (context.mounted) toast(context, 'No se pudo hacer la captura');
  }
}

class _Stroke {
  _Stroke(this.rect, this.color) : points = [];
  final bool rect;
  final Color color;
  final List<Offset> points;
}

class AnnotatePage extends StatefulWidget {
  const AnnotatePage(this.image, {super.key});
  final List<int> image;
  @override
  State<AnnotatePage> createState() => _AnnotatePageState();
}

class _AnnotatePageState extends State<AnnotatePage> {
  final key = GlobalKey();
  final strokes = <_Stroke>[];
  bool rectTool = false;
  Color color = const Color(0xFFE5243B);

  Future<File?> _save() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1.5);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final s = Platform.pathSeparator;
    final dir = Directory('$userHome${s}Pictures${s}Kairo')..createSync(recursive: true);
    final n = DateTime.now();
    final f = File('${dir.path}${s}Captura ${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')} ${n.hour.toString().padLeft(2, '0')}.${n.minute.toString().padLeft(2, '0')}.${n.second.toString().padLeft(2, '0')}.png');
    await f.writeAsBytes(data.buffer.asUint8List());
    return f;
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget tool(IconData i, String tip, bool on, VoidCallback f) => IconButton(
          tooltip: tip,
          onPressed: f,
          icon: Icon(i, color: on ? k.accent : k.dim),
        );
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        backgroundColor: k.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Captura anotada', style: display(context, 17)),
        actions: [
          tool(Icons.edit_rounded, 'Lápiz', !rectTool, () => setState(() => rectTool = false)),
          tool(Icons.crop_square_rounded, 'Rectángulo', rectTool, () => setState(() => rectTool = true)),
          for (final c in const [Color(0xFFE5243B), Color(0xFFF5B83D), Color(0xFF3DDC84), Color(0xFF4D9BFF)])
            GestureDetector(
              onTap: () => setState(() => color = c),
              child: Container(
                width: 20,
                height: 20,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: color == c ? Colors.white : Colors.transparent, width: 2)),
              ),
            ),
          tool(Icons.undo_rounded, 'Deshacer', false, () => setState(() => strokes.isEmpty ? null : strokes.removeLast())),
          const SizedBox(width: 8),
          Btn('Copiar', icon: KI.clip, small: true, onTap: () async {
            final f = await _save();
            if (f == null) return;
            // Copia el archivo: se pega como imagen en chats, correos y documentos.
            await Process.run('powershell', ['-NoProfile', '-Command', "Set-Clipboard -LiteralPath '${f.path.replaceAll("'", "''")}'"]);
            if (context.mounted) toast(context, 'Copiada: ya puedes pegarla');
          }),
          const SizedBox(width: 6),
          Btn('Guardar', icon: KI.download, small: true, kind: BtnKind.primary, onTap: () async {
            final f = await _save();
            if (f != null && context.mounted) {
              toast(context, 'Guardada en Imágenes/Kairo');
              Navigator.pop(context);
            }
          }),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          panEnabled: false,
          child: RepaintBoundary(
            key: key,
            child: GestureDetector(
              onPanStart: (d) => setState(() => strokes.add(_Stroke(rectTool, color)..points.addAll([d.localPosition, d.localPosition]))),
              onPanUpdate: (d) => setState(() {
                final st = strokes.last;
                if (st.rect) {
                  st.points[1] = d.localPosition;
                } else {
                  st.points.add(d.localPosition);
                }
              }),
              child: CustomPaint(
                foregroundPainter: _Painter(strokes),
                child: Image.memory(Uint8List.fromList(widget.image), fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.strokes);
  final List<_Stroke> strokes;
  @override
  void paint(Canvas c, Size size) {
    for (final s in strokes) {
      final p = Paint()
        ..color = s.color
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (s.rect) {
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromPoints(s.points[0], s.points[1]), const Radius.circular(4)), p);
      } else {
        final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (final q in s.points.skip(1)) {
          path.lineTo(q.dx, q.dy);
        }
        c.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Painter o) => true;
}
