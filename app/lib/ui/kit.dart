import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';
import 'icons.dart';
import '../prefs.dart';
import 'i18n.dart';

/// Colores de Kairo: cristal negro, plata y luz azul fría («ónix», oscuro) o metal claro («platino», claro).
class K {
  const K._(this.dark,
      {required this.accent,
      required this.act,
      required this.bad,
      required this.met,
      required this.onMet,
      required this.fg,
      required this.ink2,
      required this.mute,
      required this.line,
      required this.next,
      required this.nextLine,
      required this.bg,
      required this.s1,
      required this.q,
      required this.q2,
      required this.ok,
      required this.okGlow,
      required this.fill,
      required this.sil,
      required this.onFill,
      required this.seg,
      required this.amber,
      required this.tile,
      required this.glow});
  final bool dark;

  /// accent = luz azul; act = el mismo azul para texto; bad = peligro y errores.
  final Color accent, act, bad, onMet, fg, ink2, mute, line, next, nextLine, bg, s1, q, q2, okGlow, sil, onFill, amber, glow;

  /// met = botón principal (plata); ok = interruptor encendido; fill = relleno de deslizadores; seg = opción elegida; tile = fondo de icono.
  final List<Color> met, ok, fill, seg, tile;

  Color get dim => mute;
  Color get s2 => q;
  Color get line2 => q2;
  Color get accentSoft => accent.withValues(alpha: dark ? .15 : .12);
  Color get green => accent;
  Color get blue => act;

  static const darkK = K._(true,
      accent: Color(0xFFA9C3FF),
      act: Color(0xFFBCD0FF),
      bad: Color(0xFFFF9AA6),
      met: [Color(0xFFFFFFFF), Color(0xFFB3BED3)],
      onMet: Color(0xFF0A0E16),
      fg: Color(0xFFF2F5FB),
      ink2: Color(0xFFC5CDDB),
      mute: Color(0xFF939DB1),
      line: Color(0x1CBECEF0),
      next: Color(0x0DA0B8F0),
      nextLine: Color(0x29C8D8FF),
      bg: Color(0xFF0A0D14),
      s1: Color(0xFF121722),
      q: Color(0x1AB2C6F0),
      q2: Color(0x30B2C6F0),
      ok: [Color(0xFF9FBCFF), Color(0xFF4C78EE)],
      okGlow: Color(0x8C5C88FF),
      fill: [Color(0xFFF6F8FF), Color(0xFFAEB9CF)],
      sil: Color(0xFFDBE3F2),
      onFill: Color(0xFF0A0E16),
      seg: [Color(0xFF566179), Color(0xFF38425A)],
      amber: Color(0xFFF2C069),
      tile: [Color(0xFF465270), Color(0xFF171D2B)],
      glow: Color(0xBF749CFF));

  static const lightK = K._(false,
      accent: Color(0xFF3F6FE6),
      act: Color(0xFF2A56C6),
      bad: Color(0xFFB4233C),
      met: [Color(0xFF39445A), Color(0xFF0E121B)],
      onMet: Color(0xFFFFFFFF),
      fg: Color(0xFF10141D),
      ink2: Color(0xFF394357),
      mute: Color(0xFF555F73),
      line: Color(0x1C141E34),
      next: Color(0x9EFFFFFF),
      nextLine: Color(0xE6FFFFFF),
      bg: Color(0xFFEEF1F6),
      s1: Color(0xFFFFFFFF),
      q: Color(0x121A2642),
      q2: Color(0x241A2642),
      ok: [Color(0xFF6F97FF), Color(0xFF2F5FE0)],
      okGlow: Color(0x594670F0),
      fill: [Color(0xFF3D485F), Color(0xFF141926)],
      sil: Color(0xFF222A3A),
      onFill: Color(0xFFFFFFFF),
      seg: [Color(0xFFFFFFFF), Color(0xFFEEF2F8)],
      amber: Color(0xFF80540A),
      tile: [Color(0xFF59657F), Color(0xFF262E40)],
      glow: Color(0x663F6FE6));

  /// Color de la luz: (nombre, oscuro, claro).
  static final palettes = <(String, Color, Color)>[
    ('Azul hielo', const Color(0xFFA9C3FF), const Color(0xFF3F6FE6)),
    ('Plata', const Color(0xFFE6EBF5), const Color(0xFF46516A)),
    ('Aguamarina', const Color(0xFF8FD8CC), const Color(0xFF1C7F71)),
    ('Champán', const Color(0xFFE2C48F), const Color(0xFF8A6420)),
    ('Rosa', const Color(0xFFE6A1AE), const Color(0xFFB0455C)),
    // Sigue el color del sistema (acento de Windows o Material You en Android 12+).
    ('Sistema', const Color(0xFFA9C3FF), const Color(0xFF3F6FE6)),
    // Color elegido por el usuario (Ajustes › General).
    ('Propio', const Color(0xFFA9C3FF), const Color(0xFF3F6FE6)),
  ];

  static const systemIndex = 5, customIndex = 6;

  /// Pone el color propio (se ajusta para que se lea bien en tema oscuro y claro).
  static void setCustom(Color c) {
    final h = HSLColor.fromColor(c);
    palettes[customIndex] = ('Propio', h.withLightness(h.lightness.clamp(.68, .84)).toColor(), h.withLightness(h.lightness.clamp(.3, .45)).toColor());
  }

  /// Lee el acento del sistema operativo y lo pone en la paleta «Sistema». Sin coste si falla.
  static Future<void> loadSystemAccent() async {
    Color? c;
    try {
      if (Platform.isWindows) {
        final r = await Process.run('reg', ['query', r'HKCU\Software\Microsoft\Windows\DWM', '/v', 'AccentColor']);
        final m = RegExp(r'0x([0-9a-fA-F]{6,8})').firstMatch('${r.stdout}');
        if (m != null) {
          final v = int.parse(m[1]!, radix: 16); // 0xAABBGGRR
          c = Color.fromARGB(255, v & 255, (v >> 8) & 255, (v >> 16) & 255);
        }
      } else if (Platform.isAndroid) {
        final v = await const MethodChannel('kairo/sys').invokeMethod<int>('accent');
        if (v != null) c = Color(v);
      }
    } catch (_) {}
    if (c == null) return;
    final h = HSLColor.fromColor(c);
    palettes[systemIndex] = ('Sistema', h.withLightness(h.lightness.clamp(.7, .84)).toColor(), h.withLightness(h.lightness.clamp(.32, .42)).toColor());
  }

  static final _cache = <(bool, int, bool, int), K>{};

  static K pick(bool d) {
    final base = d ? darkK : lightK;
    final pi = Prefs.instance.palette.clamp(0, palettes.length - 1);
    final hc = Prefs.instance.contrast;
    if (pi == 0 && !hc) return base;
    final a = d ? palettes[pi].$2 : palettes[pi].$3;
    return _cache.putIfAbsent((d, pi, hc, a.toARGB32()), () => base._with(a, pi != 0, hc));
  }

  K _with(Color a, bool tint, bool hc) => K._(dark,
      accent: tint ? a : accent,
      act: tint ? Color.lerp(a, dark ? Colors.white : Colors.black, .18)! : act,
      bad: bad,
      met: met,
      onMet: onMet,
      fg: hc ? (dark ? Colors.white : Colors.black) : fg,
      ink2: hc ? fg : ink2,
      mute: hc ? ink2 : mute,
      line: hc ? q2 : line,
      next: next,
      nextLine: nextLine,
      bg: bg,
      s1: s1,
      q: hc ? q2 : q,
      q2: hc ? q2.withValues(alpha: .32) : q2,
      ok: tint ? [Color.lerp(a, Colors.white, .12)!, Color.lerp(a, Colors.black, dark ? .34 : .18)!] : ok,
      okGlow: tint ? a.withValues(alpha: .45) : okGlow,
      fill: fill,
      sil: sil,
      onFill: onFill,
      seg: seg,
      amber: amber,
      tile: tile,
      glow: tint ? a.withValues(alpha: .6) : glow);

  static K of(BuildContext c) => pick(Theme.of(c).brightness == Brightness.dark);
}

const fBody = 'Inter', fCode = 'JetBrainsMono';

/// Texto en Inter con el tamaño óptico ajustado al cuerpo (como hace el navegador en el diseño).
TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, String family = fBody, double? h, double? ls}) => TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: w,
      fontVariations: [
        ui.FontVariation('wght', w.value.toDouble()),
        if (family == fBody) ui.FontVariation('opsz', size.clamp(14, 32).toDouble()),
      ],
      color: c,
      height: h ?? 1.4,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: ls,
    );

/// Títulos: apretados, como en el diseño (-0,028 em).
TextStyle display(BuildContext c, double size, {FontWeight w = FontWeight.w600, Color? col}) =>
    ts(size, w: w, c: col ?? K.of(c).fg, h: 1.15, ls: size >= 18 ? -size * .028 : 0);
TextStyle body(BuildContext c, double size, {FontWeight w = FontWeight.w400, Color? col, double? h}) => ts(size, w: w, c: col ?? K.of(c).fg, h: h);
TextStyle dim(BuildContext c, double size, {FontWeight w = FontWeight.w400}) => ts(size, w: w, c: K.of(c).mute);

/// Datos pequeños (horas, cifras): la misma letra, con cifras del mismo ancho.
TextStyle mono(BuildContext c, double size, {Color? col, FontWeight w = FontWeight.w400}) =>
    ts(math.max(size, 11.5), w: w, c: col ?? K.of(c).mute).copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);

/// Código de verdad.
TextStyle code(BuildContext c, double size, {Color? col}) => ts(size, c: col ?? K.of(c).fg, family: fCode);
TextStyle label(BuildContext c) => ts(13, w: FontWeight.w600, c: K.of(c).ink2);

ThemeData kairoTheme(Brightness b) {
  final k = K.pick(b == Brightness.dark);
  final base = ThemeData(useMaterial3: true, brightness: b, fontFamily: fBody);
  final pop = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: k.q2));
  OutlineInputBorder inp(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    // El fondo lo pinta KBg (cada página lleva el suyo): las pantallas son transparentes.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: k.s1,
    // Al pasar el ratón nada cambia de color.
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    colorScheme: ColorScheme.fromSeed(seedColor: k.accent, brightness: b).copyWith(
      primary: k.accent,
      onPrimary: k.dark ? k.onMet : Colors.white,
      secondary: k.accent,
      surface: k.s1,
      onSurface: k.fg,
      onSurfaceVariant: k.mute,
      error: k.bad,
      outline: k.q2,
      outlineVariant: k.line,
    ),
    dividerColor: k.line,
    dividerTheme: DividerThemeData(color: k.line, thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: k.fg, displayColor: k.fg, fontFamily: fBody),
    iconTheme: IconThemeData(color: k.ink2, size: 18),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: k.s1, borderRadius: BorderRadius.circular(9), border: Border.all(color: k.q2)),
      textStyle: ts(12.5, c: k.fg, w: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      waitDuration: const Duration(milliseconds: 450),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: k.dark ? const Color(0xFF1C2230) : Colors.white,
      contentTextStyle: ts(14, c: k.fg, w: FontWeight.w500),
      actionTextColor: k.act,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: k.q2)),
      width: Platform.isAndroid ? null : 460,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.dark ? const Color(0xFF151A26) : Colors.white,
      surfaceTintColor: Colors.transparent,
      barrierColor: const Color(0x9E020408),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: k.dark ? const Color(0x59E8EFFF) : k.q2)),
      titleTextStyle: ts(20, w: FontWeight.w600, c: k.fg, h: 1.25, ls: -.5),
      contentTextStyle: ts(14.5, c: k.ink2, h: 1.5),
      actionsPadding: const EdgeInsets.fromLTRB(24, 4, 24, 22),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.dark ? const Color(0xFF151A26) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      dragHandleColor: k.q2,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: k.dark ? const Color(0xFF171D2A) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: pop,
      textStyle: ts(14, c: k.fg),
    ),
    appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, foregroundColor: k.fg),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.q,
      isDense: true,
      hintStyle: ts(14, c: k.mute),
      labelStyle: ts(13, c: k.mute),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      border: inp(Colors.transparent),
      enabledBorder: inp(Colors.transparent),
      disabledBorder: inp(Colors.transparent),
      focusedBorder: inp(k.accent, 1.4),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: k.sil, foregroundColor: k.onFill, textStyle: ts(14.5, w: FontWeight.w600), shape: const StadiumBorder())),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: k.fg, textStyle: ts(14, w: FontWeight.w500), shape: const StadiumBorder())),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: BorderSide(color: k.mute, width: 1.7),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? k.accent : Colors.transparent),
      checkColor: WidgetStatePropertyAll(k.onMet),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: k.q,
      selectedColor: k.seg.first,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: ts(13, w: FontWeight.w500, c: k.fg),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: k.sil,
      inactiveTrackColor: k.q2,
      thumbColor: k.dark ? Colors.white : k.sil,
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: k.accent, linearTrackColor: k.q2),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(k.q2),
      radius: const Radius.circular(8),
      thickness: const WidgetStatePropertyAll(6),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: k.accent, selectionColor: k.accent.withValues(alpha: .28)),
    visualDensity: Prefs.instance.dense ? VisualDensity.compact : VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _KPage(),
      TargetPlatform.windows: _KPage(),
      TargetPlatform.linux: _KPage(),
      TargetPlatform.macOS: _KPage(),
    }),
  );
}

/// Cada página lleva su propio fondo, así una no se transparenta sobre otra al abrirse.
class _KPage extends PageTransitionsBuilder {
  const _KPage();
  @override
  Widget buildTransitions<T>(PageRoute<T> r, BuildContext c, Animation<double> a, Animation<double> b, Widget child) =>
      const FadeForwardsPageTransitionsBuilder().buildTransitions(r, c, a, b, KBg(child: child));
}

// ─────────────── Pintura: degradados como en el diseño, fondo y cristal ───────────────

/// Degradado lineal con el ángulo de CSS (0° = hacia arriba, 90° = derecha).
ui.Shader cssGrad(Rect r, double deg, List<Color> colors, [List<double>? stops]) {
  final a = deg * math.pi / 180, s = math.sin(a), c = math.cos(a);
  final l = (r.width * s).abs() + (r.height * c).abs();
  final d = Offset(s, -c) * (l / 2);
  return ui.Gradient.linear(r.center - d, r.center + d, colors, stops ?? (colors.length == 2 ? null : [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]));
}

LinearGradient down(List<Color> c) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c);
const tileGrad = Alignment(-.5, -1);

/// Fondo de la ventana: negro azulado con una luz plateada arriba y otra azul abajo.
class KBg extends StatelessWidget {
  const KBg({super.key, required this.child, this.small = false});
  final Widget child;

  /// Ventanitas (mini, bandeja): degradado simple.
  final bool small;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.passthrough, children: [
        // El fondo va en su propia capa: no se vuelve a dibujar cuando cambia lo de encima.
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(isComplex: true, painter: _BgPainter(Theme.of(context).brightness == Brightness.dark, small, K.of(context).accent)))),
        RepaintBoundary(child: child),
      ]);
}

class _BgPainter extends CustomPainter {
  _BgPainter(this.dark, this.small, this.acc);
  final bool dark, small;
  final Color acc;

  void _glow(Canvas c, Size s, Offset at, double rx, double ry, Color col) {
    final m = Matrix4.identity()
      ..translateByDouble(at.dx, at.dy, 0, 1)
      ..scaleByDouble(rx, ry, 1, 1);
    c.drawRect(Offset.zero & s, Paint()..shader = ui.Gradient.radial(Offset.zero, 1, [col, col.withValues(alpha: 0)], [0, .7], TileMode.clamp, m.storage));
  }

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    if (small) {
      c.drawRect(r, Paint()..shader = cssGrad(r, 160, dark ? const [Color(0xFF1B2233), Color(0xFF090C14), Color(0xFF090C14)] : const [Color(0xFFFFFFFF), Color(0xFFE3E8F1), Color(0xFFE3E8F1)], [0, .7, 1]));
      return;
    }
    c.drawRect(r, Paint()..shader = cssGrad(r, 180, dark ? const [Color(0xFF0A0D14), Color(0xFF05070B)] : const [Color(0xFFE6EAF1), Color(0xFFD6DCE7)]));
    _glow(c, s, Offset(s.width * 1.04, s.height * 1.06), 900, 480, dark ? const Color(0x42406AEB) : const Color(0x475C88FF));
    _glow(c, s, Offset(s.width * .10, s.height * -.06), 1000, 420, dark ? const Color(0x429EB4E8) : const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_BgPainter o) => o.dark != dark || o.small != small;
}

enum GlassKind { panel, bar }

/// Panel de cristal: relleno translúcido, filo metálico que recoge la luz y sombra profunda.
class Glass extends StatelessWidget {
  const Glass({super.key, this.child, this.pad, this.radius = 22, this.kind = GlassKind.panel, this.shadow = true, this.width, this.height, this.margin, this.clip = false});
  final Widget? child;
  final EdgeInsets? pad;
  final EdgeInsets? margin;
  final double radius;
  final GlassKind kind;
  final bool shadow, clip;
  final double? width, height;
  @override
  Widget build(BuildContext context) {
    Widget? w = child;
    if (clip && w != null) w = ClipRRect(borderRadius: BorderRadius.circular(radius), child: w);
    return Container(
      width: width,
      height: height,
      margin: margin,
      // Cristal y sombra en su propia capa: el texto de dentro puede cambiar sin recalcular el desenfoque.
      child: Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(isComplex: true, painter: _GlassPainter(K.of(context).dark, kind, radius, shadow)))),
        if (pad == null) w ?? const SizedBox.shrink() else Padding(padding: pad!, child: w),
      ]),
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.dark, this.kind, this.radius, this.shadow);
  final bool dark, shadow;
  final GlassKind kind;
  final double radius;

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s, rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    if (shadow) {
      c.save();
      // La sombra no se ve a través del cristal: se recorta la forma.
      c.clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(r.inflate(90))
        ..addRRect(rr));
      c.drawRRect(
          rr.shift(Offset(0, dark ? 18 : 16)),
          Paint()
            ..color = dark ? const Color(0x73000000) : const Color(0x241E2C4E)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, dark ? 22 : 18));
      c.restore();
    }
    final bar = kind == GlassKind.bar;
    final (edge, es) = switch ((dark, bar)) {
      (true, false) => (const [Color(0x9EE8EFFF), Color(0x2196ACDC), Color(0x1A96ACDC), Color(0x858CB0FF)], const [0.0, .32, .68, 1.0]),
      (true, true) => (const [Color(0xD9F0F5FF), Color(0x3896ACDC), Color(0x2E96ACDC), Color(0xCC8CB0FF)], const [0.0, .35, .65, 1.0]),
      (false, false) => (const [Color(0xFFFFFFFF), Color(0x47788AB0), Color(0x3D788AB0), Color(0x8C5682FF)], const [0.0, .4, .7, 1.0]),
      (false, true) => (const [Color(0xFFFFFFFF), Color(0x59788AB0), Color(0x995682FF)], const [0.0, .4, 1.0]),
    };
    final (fill, deg) = switch ((dark, bar)) {
      (true, false) => (const [Color(0xBD2A3347), Color(0xDB0D111A)], 160.0),
      (true, true) => (const [Color(0xF7262E40), Color(0xFA10141E)], 180.0),
      (false, false) => (const [Color(0xEBFFFFFF), Color(0xC7F4F7FC)], 160.0),
      (false, true) => (const [Color(0xFFFFFFFF), Color(0xFFF3F6FB)], 180.0),
    };
    c.drawRRect(rr, Paint()..shader = cssGrad(r, 155, edge, es));
    final i = r.deflate(1);
    c.drawRRect(RRect.fromRectAndRadius(i, Radius.circular(math.max(0, radius - 1))), Paint()..shader = cssGrad(i, deg, fill));
  }

  @override
  bool shouldRepaint(_GlassPainter o) => o.dark != dark || o.kind != kind || o.radius != radius || o.shadow != shadow;
}

/// Línea de luz («ahora»).
class NowLine extends StatelessWidget {
  const NowLine({super.key, this.opacity = 1});
  final double opacity;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Opacity(
      opacity: opacity,
      child: Container(
        height: 2,
        decoration: BoxDecoration(color: k.accent, borderRadius: BorderRadius.circular(1), boxShadow: [BoxShadow(color: k.glow, blurRadius: k.dark ? 18 : 14)]),
      ),
    );
  }
}

// ─────────────── Marca ───────────────

/// Estrella de cuatro puntas con una órbita inclinada. Pequeña: plana, del color del texto. Grande: metal facetado.
/// Con [tile], el icono completo: cristal negro con filo de plata y luz azul.
class KLogo extends StatelessWidget {
  const KLogo(this.size, {super.key, this.tile = false, this.metal});
  final double size;
  final bool tile;
  final bool? metal;
  @override
  Widget build(BuildContext context) {
    final big = metal ?? size > 48;
    if (tile) return CustomPaint(size: Size.square(size), painter: KTilePainter());
    return CustomPaint(size: Size.square(size), painter: big ? const KMetalPainter() : KFlatPainter(K.of(context).fg));
  }
}

final _flatStar = parseSvgPathData('M512 40C530 370 600 482 800 512C600 542 530 654 512 984C494 654 424 542 224 512C424 482 494 370 512 40Z');
final _s1 = parseSvgPathData('M512 512L512 84C524 380 622 494 858 512Z');
final _s2 = parseSvgPathData('M512 512L858 512C622 530 524 644 512 940Z');
final _s3 = parseSvgPathData('M512 512L512 940C500 644 402 530 166 512Z');
final _s4 = parseSvgPathData('M512 512L166 512C402 494 500 380 512 84Z');
final _ringB = parseSvgPathData('M-468 0A468 208 0 0 1 468 0L372 0A372 142 0 0 0 -372 0Z');
final _ringF = parseSvgPathData('M-468 0A468 208 0 0 0 468 0L372 0A372 142 0 0 1 -372 0Z');
final _hiB = parseSvgPathData('M-372 0A372 142 0 0 1 372 0');
final _hiF = parseSvgPathData('M-468 0A468 208 0 0 0 468 0');

class KFlatPainter extends CustomPainter {
  const KFlatPainter(this.c);
  final Color c;
  @override
  void paint(Canvas cv, Size s) {
    cv.save();
    cv.scale(s.width / 1024);
    cv.drawPath(_flatStar, Paint()..color = c);
    cv.translate(512, 512);
    cv.rotate(-31 * math.pi / 180);
    cv.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 932, height: 412),
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 66);
    cv.restore();
  }

  @override
  bool shouldRepaint(KFlatPainter o) => o.c != c;
}

class KMetalPainter extends CustomPainter {
  const KMetalPainter({this.glow = true});
  final bool glow;

  static Paint _g(Rect r, Offset a, Offset b, List<int> c, [List<double>? st]) => Paint()
    ..shader = ui.Gradient.linear(Offset(r.left + r.width * a.dx, r.top + r.height * a.dy), Offset(r.left + r.width * b.dx, r.top + r.height * b.dy), [for (final x in c) Color(x)], st);

  @override
  void paint(Canvas cv, Size s) {
    final z = s.width;
    cv.save();
    cv.scale(z / 1024);
    if (glow) {
      final b = Paint()
        ..color = const Color(0x8C78A0FF)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1024 * .03);
      for (final p in [_s1, _s2, _s3, _s4]) {
        cv.drawPath(p, b);
      }
      _rot(cv, () {
        cv.drawPath(_ringB, b);
        cv.drawPath(_ringF, b);
      });
    }
    const l = Offset(0, 0), r = Offset(1, 0);
    _rot(cv, () {
      cv.drawPath(_ringB, _g(_ringB.getBounds(), l, r, [0xFFF7F9FF, 0xFFB7C0D3, 0xFF6F7A94, 0xFFA5AFC5, 0xFFFFFFFF], [0, .2, .5, .8, 1]));
      cv.drawPath(
          _hiB,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = const Color(0x8CFFFFFF));
    });
    cv.drawPath(_s1, _g(_s1.getBounds(), const Offset(0, 1), const Offset(1, 0), [0xFF8F9AB1, 0xFFE4E9F5]));
    cv.drawPath(_s2, _g(_s2.getBounds(), l, const Offset(1, 1), [0xFFB4BDD1, 0xFF6F7A93]));
    cv.drawPath(_s3, Paint()..color = const Color(0xFFC3CBDC));
    cv.drawPath(_s4, Paint()..color = const Color(0xFFF8FAFF));
    _rot(cv, () {
      cv.drawPath(_ringF, _g(_ringF.getBounds(), l, r, [0xFFF7F9FF, 0xFFAAB4C9, 0xFFEEF2FB, 0xFF97A2BA, 0xFFFFFFFF], [0, .22, .5, .78, 1]));
      cv.drawPath(
          _hiF,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = const Color(0xCCFFFFFF));
    });
    cv.restore();
  }

  static void _rot(Canvas cv, VoidCallback f) {
    cv.save();
    cv.translate(512, 512);
    cv.rotate(-31 * math.pi / 180);
    f();
    cv.restore();
  }

  @override
  bool shouldRepaint(KMetalPainter o) => false;
}

/// El icono de la app: baldosa de cristal negro.
class KTilePainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    final z = s.width, r = Offset.zero & s, bw = math.max(1.0, (z * .012).roundToDouble());
    final rr = RRect.fromRectAndRadius(r, Radius.circular(z * .235));
    cv.drawRRect(rr, Paint()..shader = cssGrad(r, 150, const [Color(0xFFF4F7FF), Color(0xFF5C6782), Color(0xFF39435A), Color(0xFF9DBCFF)], [0, .3, .62, 1]));
    final i = r.deflate(bw), ir = RRect.fromRectAndRadius(i, Radius.circular(z * .235 - bw));
    cv.drawRRect(ir, Paint()..shader = cssGrad(i, 170, const [Color(0xFF242B3B), Color(0xFF06080D), Color(0xFF06080D)], [0, .62, 1]));
    final m = Matrix4.identity()
      ..translateByDouble(i.left + i.width * .62, i.top + i.height * 1.08, 0, 1)
      ..scaleByDouble(i.width * .9, i.height * .6, 1, 1);
    cv.drawRRect(ir, Paint()..shader = ui.Gradient.radial(Offset.zero, 1, [const Color(0x8C4E7CFF), const Color(0x004E7CFF)], [0, .7], TileMode.clamp, m.storage));
    cv.drawRRect(ir, Paint()..shader = cssGrad(i, 118, const [Color(0x21FFFFFF), Color(0x0AFFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF)], [0, .34, .344, 1]));
    final w = z * (z > 48 ? .8 : .86);
    cv.save();
    cv.translate((z - w) / 2, (z - w) / 2);
    (z > 48 ? const KMetalPainter() : const KFlatPainter(Color(0xFFF2F5FC))).paint(cv, Size.square(w));
    cv.restore();
  }

  @override
  bool shouldRepaint(KTilePainter o) => false;
}

// ─────────────── Componentes ───────────────

/// Panel de cristal con los parámetros de siempre ([color] lo vuelve liso, para avisos).
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.pad = const EdgeInsets.all(18), this.margin, this.color, this.border, this.radius = 22});
  final Widget child;
  final EdgeInsets pad;
  final EdgeInsets? margin;
  final Color? color, border;
  final double radius;
  @override
  Widget build(BuildContext context) {
    if (color == null && border == null) return Glass(radius: radius, pad: pad, margin: margin, child: child);
    final k = K.of(context);
    return Container(
      margin: margin,
      padding: pad,
      decoration: BoxDecoration(color: color ?? k.q, borderRadius: BorderRadius.circular(radius), border: Border.all(color: border ?? Colors.transparent)),
      child: child,
    );
  }
}

enum BtnKind { primary, ghost, soft, danger }

/// Botón en cápsula: plata para la acción principal, cristal para el resto.
class Btn extends StatelessWidget {
  const Btn(this.text, {super.key, this.onTap, this.icon, this.kind = BtnKind.soft, this.wide = false, this.small = false, this.busy = false, this.height, this.size});
  final String text;
  final VoidCallback? onTap;
  final KIconData? icon;
  final BtnKind kind;
  final bool wide, small, busy;
  final double? height, size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final off = onTap == null || busy, p = kind == BtnKind.primary;
    final fg = p ? k.onMet : (kind == BtnKind.danger ? k.bad : k.fg);
    final h = height ?? (small ? 30.0 : 40.0), fs = size ?? (small ? 13.0 : 14.5);
    final row = Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (busy)
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
      else if (icon != null)
        KIcon(icon, size: small ? 15 : 18, color: fg),
      if ((busy || icon != null) && text.isNotEmpty) SizedBox(width: small ? 7 : 8),
      if (text.isNotEmpty) Flexible(child: Text(tr(text), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(fs, w: p ? FontWeight.w600 : FontWeight.w500, c: fg))),
    ]);
    return Press(
      enabled: !off,
      child: AnimatedOpacity(
        duration: motionOn ? const Duration(milliseconds: 180) : Duration.zero,
        opacity: off && !busy ? .45 : 1,
        child: Container(
          height: h,
          width: wide ? double.infinity : null,
          decoration: BoxDecoration(
            color: p ? null : k.q,
            gradient: p ? down(k.met) : null,
            borderRadius: BorderRadius.circular(h / 2),
            boxShadow: p && !small ? [BoxShadow(color: k.okGlow.withValues(alpha: .28), blurRadius: 18, offset: const Offset(0, 6))] : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: off ? null : onTap,
              borderRadius: BorderRadius.circular(h / 2),
              child: Padding(padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20), child: row),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón redondo de icono. [fill]: con fondo de cristal (barra superior, controles); [metal]: plata.
class IconB extends StatelessWidget {
  const IconB(this.icon, {super.key, required this.tip, this.onTap, this.active = false, this.color, this.size = 34, this.fill = false, this.metal = false, this.iconSize, this.flip = false});
  final KIconData icon;
  final String tip;
  final VoidCallback? onTap;
  final bool active, fill, metal, flip;
  final Color? color;
  final double size;
  final double? iconSize;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final z = iconSize ?? (size * .53).clamp(14, 22).toDouble();
    return Tooltip(
      message: tr(tip),
      child: Press(
        enabled: onTap != null,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: metal ? null : (fill || active ? k.q : Colors.transparent),
              gradient: metal ? down(k.met) : null,
              boxShadow: metal ? [BoxShadow(color: k.okGlow, blurRadius: k.dark ? 14 : 10)] : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: Transform.flip(flipX: flip, child: KIcon(icon, size: z, color: color ?? (metal ? k.onMet : (active ? k.fg : k.ink2)))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón pequeño de estado con punto de color o icono.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color, this.onTap, this.icon, this.tip});
  final String text;
  final Color? color;
  final VoidCallback? onTap;
  final KIconData? icon;
  final String? tip;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final c = color ?? k.mute;
    final w = Material(
      color: k.q,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) KIcon(icon, size: 15, color: c) else Dot(c),
            const SizedBox(width: 7),
            Text(tr(text), style: ts(13, w: FontWeight.w500, c: k.fg)),
          ]),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tr(tip!), child: w);
  }
}

class Dot extends StatelessWidget {
  const Dot(this.c, {super.key, this.size = 7, this.pulse = false});
  final Color c;
  final double size;
  final bool pulse;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: .6), blurRadius: pulse ? 10 : 6)]),
      );
}

/// Interruptor: encendido, azul con luz; apagado, cristal.
class KSw extends StatelessWidget {
  const KSw({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final d = motionOn ? const Duration(milliseconds: 200) : Duration.zero;
    return Semantics(
      toggled: value,
      button: true,
      child: FocusableActionDetector(
        mouseCursor: onChanged == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onChanged?.call(!value))},
        child: GestureDetector(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Opacity(
            opacity: onChanged == null ? .45 : 1,
            child: AnimatedContainer(
              duration: d,
              width: 42,
              height: 25,
              padding: const EdgeInsets.all(2),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                gradient: down(value ? k.ok : [k.q2, k.q2]),
                borderRadius: BorderRadius.circular(13),
                boxShadow: value ? [BoxShadow(color: k.okGlow, blurRadius: k.dark ? 14 : 10)] : const [],
              ),
              child: Container(
                width: 21,
                height: 21,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: down(const [Color(0xFFFFFFFF), Color(0xFFCDD5E4)]),
                  boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 4, offset: Offset(0, 1))],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selector de opciones en línea. [tabs]: el de la barra superior (más alto).
class Seg<V> extends StatelessWidget {
  const Seg(this.items, this.value, this.on, {super.key, this.tabs = false});
  final List<(V, String)> items;
  final V value;
  final ValueChanged<V> on;
  final bool tabs;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: k.q, borderRadius: BorderRadius.circular(tabs ? 11 : 10)),
      child: Wrap(spacing: 2, runSpacing: 2, children: [
        for (final i in items)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => on(i.$1),
              child: AnimatedContainer(
                duration: motionOn ? const Duration(milliseconds: 160) : Duration.zero,
                height: tabs ? 30 : 28,
                padding: EdgeInsets.symmetric(horizontal: tabs ? 20 : (MediaQuery.sizeOf(context).width < 600 ? 11 : 13)),
                decoration: BoxDecoration(
                  gradient: down(value == i.$1 ? k.seg : [k.seg.first.withValues(alpha: 0), k.seg.last.withValues(alpha: 0)]),
                  borderRadius: BorderRadius.circular(tabs ? 8 : 7),
                  border: Border(top: BorderSide(color: value == i.$1 ? Colors.white.withValues(alpha: .28) : Colors.transparent)),
                  boxShadow: value == i.$1 ? [BoxShadow(color: Colors.black.withValues(alpha: k.dark ? .3 : .12), blurRadius: tabs ? 8 : 5, offset: Offset(0, tabs ? 2 : 1))] : const [],
                ),
                child: Center(widthFactor: 1, child: Text(tr(i.$2), style: ts(tabs ? 13.5 : 13, w: value == i.$1 ? FontWeight.w600 : FontWeight.w500, c: value == i.$1 ? k.fg : k.ink2))),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Botón con menú desplegable.
class Sel<V> extends StatelessWidget {
  const Sel(this.items, this.value, this.on, {super.key});
  final List<(V, String)> items;
  final V value;
  final ValueChanged<V> on;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final cur = items.where((i) => i.$1 == value).firstOrNull?.$2 ?? '$value';
    return PopupMenuButton<int>(
      tooltip: '',
      borderRadius: BorderRadius.circular(9),
      position: PopupMenuPosition.under,
      onSelected: (i) => on(items[i].$1),
      itemBuilder: (_) => [
        for (final (i, x) in items.indexed)
          PopupMenuItem(value: i, height: 36, child: Text(tr(x.$2), style: ts(14, w: x.$1 == value ? FontWeight.w600 : FontWeight.w400, c: x.$1 == value ? k.act : k.fg))),
      ],
      child: SelBox(cur),
    );
  }
}

class SelBox extends StatelessWidget {
  const SelBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      height: 30,
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(color: k.q, borderRadius: BorderRadius.circular(9)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(tr(text), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: FontWeight.w500, c: k.fg))),
        const SizedBox(width: 7),
        KIcon(KI.chevronDown, size: 14, color: k.ink2),
      ]),
    );
  }
}

/// Icono en baldosa de acero (barra de Ajustes, tarjetas grandes).
class KTile extends StatelessWidget {
  const KTile(this.icon, {super.key, this.size = 25, this.iconSize = 16, this.radius = 7});
  final KIconData icon;
  final double size, iconSize, radius;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: const Alignment(-.35, -1), end: const Alignment(.35, 1), colors: K.of(context).tile),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0x42E2EBFF)),
        ),
        child: KIcon(icon, size: iconSize, color: const Color(0xFFF4F7FF)),
      );
}

/// Deslizador grueso horizontal: se arrastra por cualquier parte.
class HSlide extends StatelessWidget {
  const HSlide(this.icon, this.value, {super.key, this.onChanged, this.onEnd, this.tip = ''});
  final KIconData icon;
  final double value; // 0–100
  final ValueChanged<double>? onChanged, onEnd;
  final String tip;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    // Sin LayoutBuilder: va dentro de tarjetas que igualan su altura.
    double at(Offset p) => (p.dx / (context.size?.width ?? 1) * 100).clamp(0, 100).roundToDouble();
    return Semantics(
      slider: true,
      label: tip,
      value: '${value.round()} %',
      child: GestureDetector(
        onTapUp: onChanged == null
            ? null
            : (d) {
                onChanged!(at(d.localPosition));
                onEnd?.call(at(d.localPosition));
              },
        onHorizontalDragUpdate: onChanged == null ? null : (d) => onChanged!(at(d.localPosition)),
        onHorizontalDragEnd: onChanged == null ? null : (d) => onEnd?.call(value),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
            height: 30,
            color: k.q2,
            child: Stack(children: [
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: value.clamp(0, 100) / 100, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(gradient: down(k.fill)))),
                ),
              ),
              Positioned(left: 8, top: 7, child: KIcon(icon, size: 16, color: value > 8 ? k.onFill : k.ink2)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Deslizador grueso vertical con su nombre y porcentaje debajo.
class VFade extends StatelessWidget {
  const VFade(this.name, this.value, this.icon, {super.key, this.h = 228, this.w = 68, this.onChanged, this.onEnd});
  final String name;
  final double value, h, w;
  final KIconData icon;
  final ValueChanged<double>? onChanged, onEnd;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    double at(Offset p) => ((1 - p.dy / h) * 100).clamp(0, 100).roundToDouble();
    final hi = value > 26;
    return Opacity(
      opacity: onChanged == null ? .5 : 1,
      child: SizedBox(
        width: w + 14,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            onTapUp: onChanged == null
                ? null
                : (d) {
                    onChanged!(at(d.localPosition));
                    onEnd?.call(at(d.localPosition));
                  },
            onVerticalDragUpdate: onChanged == null ? null : (d) => onChanged!(at(d.localPosition)),
            onVerticalDragEnd: onChanged == null ? null : (d) => onEnd?.call(value),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: w,
                height: h,
                color: k.q,
                child: Stack(children: [
                  Positioned(left: 0, right: 0, bottom: 0, height: h * value / 100, child: DecoratedBox(decoration: BoxDecoration(gradient: down(k.fill)))),
                  Positioned(left: 0, right: 0, bottom: hi ? 17 : h * value / 100 + 10, child: KIcon(icon, size: 20, color: hi ? k.onFill : k.ink2)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(tr(name), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w500, c: k.fg)),
          Text('${value.round()} %', style: ts(13, c: k.mute)),
        ]),
      ),
    );
  }
}

/// Zona pulsable de una fila: se ilumina solo al pulsar, con una pastilla redondeada. Al pasar el ratón no cambia nada
/// (así lo pidió el usuario).
class RowTap extends StatefulWidget {
  const RowTap({super.key, required this.child, this.onTap, this.bleed = 10});
  final Widget child;
  final VoidCallback? onTap;
  final double bleed;
  @override
  State<RowTap> createState() => _RowTapState();
}

class _RowTapState extends State<RowTap> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    final k = K.of(context);
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => down = true),
          onTapUp: (_) => setState(() => down = false),
          onTapCancel: () => setState(() => down = false),
          onTap: widget.onTap,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: -widget.bleed,
              right: -widget.bleed,
              top: 3,
              bottom: 3,
              child: AnimatedContainer(
                duration: motionOn ? const Duration(milliseconds: 140) : Duration.zero,
                decoration: BoxDecoration(color: down ? k.q : k.q.withValues(alpha: 0), borderRadius: BorderRadius.circular(11)),
              ),
            ),
            widget.child,
          ]),
        ),
      ),
    );
  }
}

/// Ventana emergente: cristal sobre el fondo desenfocado, título con botón de cerrar y acciones a la derecha.
class KDialog extends StatelessWidget {
  const KDialog({super.key, this.title, this.content, this.actions = const [], this.icon});
  final Widget? title, content;
  final List<Widget> actions;
  final KIconData? icon;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    // Un único «Cerrar» sobra: para eso está la X.
    final only = actions.length == 1 && actions.first is Btn && (actions.first as Btn).text == 'Cerrar';
    final acts = only ? const <Widget>[] : actions;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final card = Glass(
      kind: GlassKind.bar,
      radius: 28,
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
          child: IntrinsicWidth(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (title != null)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (icon != null) ...[KTile(icon!, size: 34, iconSize: 19, radius: 10), const SizedBox(width: 14)],
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: icon == null ? 2 : 4),
                      child: DefaultTextStyle(style: ts(20, w: FontWeight.w600, c: k.fg, h: 1.25, ls: -.5), child: title!),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Transform.translate(offset: const Offset(6, -4), child: IconB(KI.close, tip: 'Cerrar', size: 32, iconSize: 15, fill: true, onTap: () => Navigator.maybePop(context))),
                ]),
              if (title != null && content != null) const SizedBox(height: 16),
              if (content != null) Flexible(child: DefaultTextStyle(style: ts(14.5, c: k.ink2, h: 1.5), child: content!)),
              if (acts.isNotEmpty) ...[
                const SizedBox(height: 22),
                Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 10, children: acts),
              ],
            ]),
          ),
        ),
      ),
    );
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9), child: const SizedBox.expand()))),
      Center(
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: MediaQuery.viewInsetsOf(context) + EdgeInsets.all(phone ? 14 : 30),
          child: Appear(
            dy: 14,
            ms: 260,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: phone ? MediaQuery.sizeOf(context).width - 28 : 340, maxWidth: 720, maxHeight: MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom - 60),
              child: card,
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Lista dentro de una ventana emergente: grupo redondeado con separadores.
class KList extends StatelessWidget {
  const KList(this.children, {super.key, this.title});
  final List<Widget> children;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null) Padding(padding: const EdgeInsets.only(left: 14, bottom: 8), child: Text(tr(title!), style: label(context))),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: k.q.withValues(alpha: k.q.a * .6), borderRadius: BorderRadius.circular(16), border: Border.all(color: k.line)),
        child: Column(children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) Divider(color: k.line), c],
        ]),
      ),
    ]);
  }
}

/// Fila de ajuste: título, descripción y control a la derecha.
class SettingRow extends StatelessWidget {
  const SettingRow(this.title, {super.key, this.sub, this.trailing, this.onTap, this.icon, this.color});
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final KIconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    // En el móvil, un selector de varias opciones va debajo del título: al lado no cabe.
    if (trailing is Seg && MediaQuery.sizeOf(context).width < 600) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(title), style: ts(14.5, c: k.fg)),
          if ((sub ?? '').isNotEmpty) Text(tr(sub!), style: ts(12.5, c: k.mute)),
          const SizedBox(height: 9),
          trailing!,
        ]),
      );
    }
    return RowTap(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: Prefs.instance.dense ? 42 : 51),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: Prefs.instance.dense ? 4 : 7),
          child: Row(children: [
            if (icon != null) ...[KIcon(icon, size: 18, color: k.mute), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(tr(title), style: ts(14.5, c: color ?? k.fg, w: color == null ? FontWeight.w400 : FontWeight.w500)),
                if (sub != null && sub!.isNotEmpty) Text(tr(sub!), style: ts(12.5, c: k.mute)),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 16), trailing!],
          ]),
        ),
      ),
    );
  }
}

/// Grupo de filas de cristal, con título encima y nota debajo.
class Section extends StatelessWidget {
  const Section(this.title, this.children, {super.key, this.note, this.gap = 22});
  final String title;
  final String? note;
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 18, bottom: 9), child: Text(tr(title), style: label(context))),
        Glass(
          radius: 16,
          pad: const EdgeInsets.symmetric(horizontal: 18),
          child: Material(
            type: MaterialType.transparency,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(color: k.line), children[i]],
            ]),
          ),
        ),
        if (note != null) Padding(padding: const EdgeInsets.fromLTRB(18, 9, 18, 0), child: Text(tr(note!), style: ts(12.5, c: k.mute, h: 1.45))),
      ]),
    );
  }
}

class Empty extends StatelessWidget {
  const Empty(this.icon, this.title, {super.key, this.sub});
  final KIconData icon;
  final String title;
  final String? sub;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KIcon(icon, size: 24, color: k.mute),
          const SizedBox(height: 10),
          Text(tr(title), style: ts(15, w: FontWeight.w500, c: k.fg), textAlign: TextAlign.center),
          if (sub != null) Text(tr(sub!), style: ts(13, c: k.mute), textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

void toast(BuildContext c, String msg) {
  final m = ScaffoldMessenger.maybeOf(c);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(tr(msg)), duration: const Duration(seconds: 3)));
}

Future<bool> confirmDialog(BuildContext c, String title, String text, {String ok = 'Continuar', bool danger = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => KDialog(
        title: Text(tr(title)),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: Text(tr(text))),
        actions: [
          Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx, false)),
          Btn(ok, kind: danger ? BtnKind.danger : BtnKind.primary, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    ) ??
    false;

String hhmm(int? ms) {
  if (ms == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  String two(int x) => x.toString().padLeft(2, '0');
  if (d.year == n.year && d.month == n.month && d.day == n.day) return '${two(d.hour)}:${two(d.minute)}';
  final y = n.subtract(const Duration(days: 1));
  if (d.year == y.year && d.month == y.month && d.day == y.day) return tr('Ayer ${two(d.hour)}:${two(d.minute)}');
  return '${two(d.day)}/${two(d.month)}${d.year == n.year ? '' : '/${d.year % 100}'}';
}

/// «hoy 18:30», «mañana 09:00» o «24/12 10:00».
String hhmmFull(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  String two(int x) => x.toString().padLeft(2, '0');
  final day = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  final hm = '${two(d.hour)}:${two(d.minute)}';
  return switch (day) { 0 => tr('hoy $hm'), 1 => tr('mañana $hm'), -1 => tr('ayer $hm'), _ => '${two(d.day)}/${two(d.month)} $hm' };
}

const copyright = '© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED';


/// ¿Hay animaciones? Se apagan con «Reducir animaciones» (o si el sistema pide reducir el movimiento).
bool get motionOn => !Prefs.instance.reduceMotion;

/// Aparición suave (desvanecido + desplazamiento corto). Con [delay] se escalonan listas y tarjetas.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.dy = 8, this.ms = 240, this.delay = 0});
  final Widget child;
  final double dy;
  final int ms, delay;
  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.ms));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    if (!motionOn) {
      _c.value = 1;
    } else if (widget.delay <= 0) {
      _c.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delay), () => mounted ? _c.forward() : null);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, c) => Opacity(opacity: _a.value, child: Transform.translate(offset: Offset(0, (1 - _a.value) * widget.dy), child: c)),
      );
}

/// Escalona la aparición: el elemento [i] aparece [step] ms después del anterior (como mucho 8 pasos).
Widget stagger(int i, Widget child, {int step = 45, double dy = 10}) => Appear(delay: (i.clamp(0, 8)) * step, dy: dy, ms: 320, child: child);

/// Respuesta física al ratón y al dedo: se eleva un poco al pasar por encima y se hunde al pulsar.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    if (!motionOn || !widget.enabled) return widget.child;
    final s = down ? .96 : 1.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onExit: (_) => down ? setState(() => down = false) : null,
      child: Listener(
        onPointerDown: (_) => setState(() => down = true),
        onPointerUp: (_) => setState(() => down = false),
        onPointerCancel: (_) => setState(() => down = false),
        child: AnimatedScale(scale: s, duration: const Duration(milliseconds: 130), curve: Curves.easeOut, child: widget.child),
      ),
    );
  }
}

/// Cambio de vista con fundido y un leve desplazamiento (pantallas, pestañas, secciones).
class KSwitch extends StatelessWidget {
  const KSwitch({super.key, required this.child, required this.id, this.ms = 260, this.align = Alignment.topCenter});
  final Widget child;
  final Object id;
  final int ms;
  final Alignment align;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: motionOn ? Duration(milliseconds: ms) : Duration.zero,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (cur, prev) => Stack(alignment: align, children: [...prev, if (cur != null) cur]),
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0, .015), end: Offset.zero).animate(a), child: c),
        ),
        child: KeyedSubtree(key: ValueKey(id), child: child),
      );
}

/// Escala toda la interfaz: se dibuja como si la ventana fuera más grande (o más pequeña) y se ajusta al hueco.
class UiScale extends StatelessWidget {
  const UiScale({super.key, required this.scale, required this.child});
  final double scale;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context);
    final size = m.size / scale;
    return MediaQuery(
      data: m.copyWith(size: size, padding: m.padding / scale, viewPadding: m.viewPadding / scale, viewInsets: m.viewInsets / scale),
      child: FittedBox(fit: BoxFit.fill, alignment: Alignment.topLeft, child: SizedBox(width: size.width, height: size.height, child: child)),
    );
  }
}

/// Firma de autoría con el icono de .lucxifvr_ (reconocimiento del creador).
class Signature extends StatelessWidget {
  const Signature({super.key, this.size = 13});
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(tr('hecho por '), style: dim(context, size)),
      Image.asset('assets/author.png', width: size + 4, height: size + 4, color: k.fg, colorBlendMode: BlendMode.srcIn, filterQuality: FilterQuality.medium),
      const SizedBox(width: 4),
      Text(tr('.lucxifvr_'), style: ts(size, w: FontWeight.w500, c: k.fg)),
    ]);
  }
}
