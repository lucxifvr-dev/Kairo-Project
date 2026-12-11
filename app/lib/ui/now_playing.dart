import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app.dart' show Session;
import 'icons.dart';
import 'i18n.dart';
import 'kit.dart';

/// Portada de la canción. Sin portada, una luna sobre el horizonte (dibujada).
class Cover extends StatelessWidget {
  const Cover(this.x, {super.key, this.size = 46, this.radius = 11});
  final Map<String, dynamic>? x;
  final double size, radius;
  @override
  Widget build(BuildContext context) {
    final art = '${x?['art'] ?? ''}'.startsWith('https://') ? '${x!['art']}' : '';
    final moon = CustomPaint(size: Size.square(size), painter: const MoonPainter());
    return Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), border: Border.all(color: const Color(0x42C8D8FF))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: art.isEmpty ? moon : Image.network(art, fit: BoxFit.cover, filterQuality: FilterQuality.medium, gaplessPlayback: true, errorBuilder: (_, __, ___) => moon),
      ),
    );
  }
}

class MoonPainter extends CustomPainter {
  const MoonPainter();
  @override
  void paint(Canvas c, Size s) {
    final z = s.width;
    c.clipRect(Offset.zero & s);
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF1D2740));
    c.drawCircle(Offset(z * .90, z * .23), z * .47, Paint()..color = const Color(0xFFE4EAF6));
    c.drawRect(Rect.fromLTWH(0, s.height - z * .36, z, z * .36), Paint()..color = const Color(0xFF0A0F1B));
  }

  @override
  bool shouldRepaint(MoonPainter o) => false;
}

/// Letra de la canción que suena (LRCLIB, gratis).
Future<void> showLyrics(BuildContext context, Session s, Map<String, dynamic> x) async {
  String? text;
  var asked = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      if (!asked) {
        asked = true;
        s.client.q('lyrics', {'artist': '${x['artist'] ?? ''}', 'title': '${x['title'] ?? ''}'}).then((r) {
          if (ctx.mounted) set(() => text = '${r['lyrics'] ?? ''}');
        }).catchError((Object _) {
          if (ctx.mounted) set(() => text = '');
        });
      }
      return KDialog(
        title: Text('${x['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        content: SizedBox(
          width: 420,
          height: 420,
          child: text == null
              ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
              : text!.isEmpty
                  ? Center(child: Text(tr('No encontré la letra de esta canción.'), style: dim(context, 14)))
                  : SingleChildScrollView(child: SelectableText(text!, style: body(context, 15, h: 1.7))),
        ),
        actions: [Text(tr('Letras de LRCLIB'), style: dim(context, 12)), Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
      );
    }),
  );
}

/// Pone en la PC algo parecido a lo que suena.
Future<void> playSimilar(BuildContext context, Session s) async {
  final r = await s.pc.run('play_similar');
  if (context.mounted && r != null) toast(context, '${r['message']}');
}

/// Cápsula de lo que suena: portada, título y barras. Al pasar el ratón salen los controles en el mismo sitio.
class PlayBar extends StatefulWidget {
  const PlayBar(this.s, {super.key, this.onOpen});
  final Session s;
  final VoidCallback? onOpen;
  @override
  State<PlayBar> createState() => _PlayBarState();
}

class _PlayBarState extends State<PlayBar> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final pc = widget.s.pc;
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) => AnimatedOpacity(
        duration: motionOn ? const Duration(milliseconds: 300) : Duration.zero,
        opacity: pc.playing ? 1 : 0,
        child: IgnorePointer(
          ignoring: !pc.playing,
          child: MouseRegion(
            onEnter: (_) => setState(() => hover = true),
            onExit: (_) => setState(() => hover = false),
            child: GestureDetector(
              onTap: widget.onOpen,
              child: Glass(kind: GlassKind.bar, radius: 20, height: 64, pad: const EdgeInsets.fromLTRB(9, 0, 16, 0), child: MusicRow(pc.music ?? const {}, controls: hover, onControl: pc.media)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Portada, título, artista y barras (o los controles).
class MusicRow extends StatelessWidget {
  const MusicRow(this.x, {super.key, this.controls = false, required this.onControl, this.cover = 46, this.radius = 11, this.titleSize = 14.5});
  final Map<String, dynamic> x;
  final bool controls;
  final void Function(String action) onControl;
  final double cover, radius, titleSize;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final on = x['playing'] == true, artist = '${x['artist'] ?? ''}';
    return Row(children: [
      Cover(x, size: cover, radius: radius),
      SizedBox(width: cover > 46 ? 13 : 12),
      Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${x['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(titleSize, w: FontWeight.w600, c: k.fg)),
          Text(artist.isEmpty ? '${x['app'] ?? ''}' : artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, c: k.mute)),
        ]),
      ),
      const SizedBox(width: 8),
      if (controls) ...[
        IconB(KI.chevronRight, tip: 'Anterior', flip: true, size: 30, iconSize: 18, onTap: () => onControl('previous')),
        IconB(on ? KI.pauseCircle : KI.playCircle, tip: on ? 'Pausar' : 'Reproducir', size: 34, iconSize: 24, color: k.fg, onTap: () => onControl('play_pause')),
        IconB(KI.chevronRight, tip: 'Siguiente', size: 30, iconSize: 18, onTap: () => onControl('next')),
      ] else
        EqBars(on: on, color: k.mute),
    ]);
  }
}

/// Barras de ecualizador que se mueven mientras suena; en pausa (o con «Reducir animaciones») se quedan quietas.
class EqBars extends StatefulWidget {
  const EqBars({super.key, required this.on, required this.color});
  final bool on;
  final Color color;
  @override
  State<EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<EqBars> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 7000));

  void _sync() {
    if (widget.on && motionOn) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(EqBars o) {
    super.didUpdateWidget(o);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: 21,
          height: 18,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 3,
                  // Vueltas enteras por ciclo: así el movimiento no da un salto al repetirse.
                  height: !widget.on ? 4 : 4 + 13 * (.5 + .5 * math.sin(2 * math.pi * _c.value * const [3, 4, 2, 5][i] + i * 1.7)),
                  decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ),
        ),
      );
}
