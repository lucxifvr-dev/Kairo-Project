import 'dart:ui' show FontVariation;
import 'package:flutter/material.dart';
import 'icons.dart';
import '../prefs.dart';
import 'i18n.dart';

/// Paleta Kairo: misma identidad que lucxifvr-dev.github.io (carmesí sobre negro cálido).
class K {
  const K._(this.dark, this.bg, this.s1, this.s2, this.line, this.line2, this.fg, this.dim, this.mute, this.accent,
      this.accentSoft, this.amber, this.green, this.blue);
  final bool dark;
  final Color bg, s1, s2, line, line2, fg, dim, mute, accent, accentSoft, amber, green, blue;

  static const darkK = K._(true, Color(0xFF0B0908), Color(0xFF141110), Color(0xFF1C1715), Color(0x14FFFFFF),
      Color(0x24FFFFFF), Color(0xFFF4EFE9), Color(0xFFA39A92), Color(0xFF6E655F), Color(0xFFE5243B),
      Color(0x24E5243B), Color(0xFFF5A524), Color(0xFF3DDC84), Color(0xFF6AA8FF));
  static const lightK = K._(false, Color(0xFFF7F3EE), Color(0xFFFFFDFA), Color(0xFFF1EBE4), Color(0x14000000),
      Color(0x24000000), Color(0xFF16110E), Color(0xFF62574F), Color(0xFF9E928A), Color(0xFFC8102E),
      Color(0x1AC8102E), Color(0xFFB86E00), Color(0xFF1E9E5A), Color(0xFF2F6FD6));

  /// Paletas de acento: (nombre, oscuro, claro). La primera es la de tu web.
  static const palettes = [
    ('Carmesí', Color(0xFFE5243B), Color(0xFFC8102E)),
    ('Ámbar', Color(0xFFF5A524), Color(0xFFB86E00)),
    ('Terminal', Color(0xFF3DDC84), Color(0xFF158A4A)),
    ('Hielo', Color(0xFF6AA8FF), Color(0xFF2F6FD6)),
    ('Violeta', Color(0xFFA78BFA), Color(0xFF6D4BD8)),
  ];

  static K of(BuildContext c) {
    final d = Theme.of(c).brightness == Brightness.dark;
    final k = d ? darkK : lightK;
    final pi = Prefs.instance.palette.clamp(0, palettes.length - 1);
    final acc = d ? palettes[pi].$2 : palettes[pi].$3;
    final hc = Prefs.instance.contrast;
    if (pi == 0 && !hc) return k;
    return K._(k.dark, k.bg, k.s1, k.s2, hc ? k.line2 : k.line, k.line2, k.fg, hc ? k.fg.withValues(alpha: .85) : k.dim, hc ? k.dim : k.mute, acc,
        acc.withValues(alpha: d ? .14 : .10), k.amber, k.green, k.blue);
  }
}

const fDisplay = 'Grotesk', fBody = 'Jakarta', fMono = 'JetBrainsMono';

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, String family = fBody, double? h, double? ls}) =>
    TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: w,
      fontVariations: [FontVariation('wght', w.value.toDouble())],
      color: c,
      height: h,
      letterSpacing: ls,
    );

TextStyle display(BuildContext c, double size, {FontWeight w = FontWeight.w600, Color? col}) =>
    ts(size, w: w, c: col ?? K.of(c).fg, family: fDisplay, h: 1.1, ls: -0.4);
TextStyle body(BuildContext c, double size, {FontWeight w = FontWeight.w400, Color? col, double? h}) =>
    ts(size, w: w, c: col ?? K.of(c).fg, h: h);
TextStyle dim(BuildContext c, double size, {FontWeight w = FontWeight.w400}) => ts(size, w: w, c: K.of(c).dim);
TextStyle mono(BuildContext c, double size, {Color? col, FontWeight w = FontWeight.w400}) =>
    ts(size, w: w, c: col ?? K.of(c).dim, family: fMono);
TextStyle label(BuildContext c) => ts(10.5, w: FontWeight.w600, c: K.of(c).mute, family: fMono, ls: 1.2);

ThemeData kairoTheme(Brightness b) {
  final base0 = b == Brightness.dark ? K.darkK : K.lightK;
  final pi = Prefs.instance.palette.clamp(0, K.palettes.length - 1);
  final acc = b == Brightness.dark ? K.palettes[pi].$2 : K.palettes[pi].$3;
  final k = K._(base0.dark, base0.bg, base0.s1, base0.s2, base0.line, base0.line2, base0.fg, base0.dim, base0.mute, acc,
      acc.withValues(alpha: .14), base0.amber, base0.green, base0.blue);
  final base = ThemeData(useMaterial3: true, brightness: b, fontFamily: fBody);
  return base.copyWith(
    scaffoldBackgroundColor: k.bg,
    canvasColor: k.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: k.accent, brightness: b).copyWith(
      primary: k.accent,
      onPrimary: Colors.white,
      secondary: k.accent,
      surface: k.s1,
      onSurface: k.fg,
      error: k.accent,
      outline: k.line2,
      outlineVariant: k.line,
    ),
    dividerColor: k.line,
    dividerTheme: DividerThemeData(color: k.line, thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: k.fg, displayColor: k.fg, fontFamily: fBody),
    iconTheme: IconThemeData(color: k.dim, size: 20),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: k.fg, borderRadius: BorderRadius.circular(8)),
      textStyle: ts(12, c: k.bg, w: FontWeight.w500),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: k.s2,
      contentTextStyle: ts(13.5, c: k.fg, w: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: k.line2)),
      width: null,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.s1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: k.line2)),
      titleTextStyle: ts(19, w: FontWeight.w600, c: k.fg, family: fDisplay),
      contentTextStyle: ts(14, c: k.dim, h: 1.45),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: k.s2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: k.line2)),
      textStyle: ts(13.5, c: k.fg),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.s2,
      isDense: true,
      hintStyle: ts(14, c: k.mute),
      labelStyle: ts(13, c: k.dim),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: k.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: k.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: k.accent, width: 1.4)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : k.dim),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? k.accent : k.s2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? k.accent : k.line2),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: k.accent, linearTrackColor: k.s2),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(k.line2),
      radius: const Radius.circular(8),
      thickness: const WidgetStatePropertyAll(6),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: k.accent, selectionColor: k.accentSoft),
    visualDensity: Prefs.instance.dense ? VisualDensity.compact : VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}

// ─────────────── Marca ───────────────

/// K geométrica con dos nodos conectados (misma geometría que el icono).
class KLogo extends StatelessWidget {
  const KLogo(this.size, {super.key, this.tile = false});
  final double size;
  final bool tile;
  @override
  Widget build(BuildContext context) {
    final mark = CustomPaint(size: Size.square(size), painter: _KPainter(K.of(context).accent));
    if (!tile) return mark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0B0908),
        borderRadius: BorderRadius.circular(size * .26),
        gradient: const RadialGradient(center: Alignment(.8, -.9), radius: 1.2, colors: [Color(0x55E5243B), Color(0x000B0908)]),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Padding(padding: EdgeInsets.all(size * .14), child: CustomPaint(painter: _KPainter(const Color(0xFFE5243B)))),
    );
  }
}

class _KPainter extends CustomPainter {
  _KPainter(this.c);
  final Color c;
  @override
  void paint(Canvas cv, Size s) {
    final w = s.width;
    Offset p(double x, double y) => Offset(x * w, y * w);
    final shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color.lerp(c, Colors.white, .18)!, Color.lerp(c, Colors.black, .3)!])
        .createShader(Offset.zero & s);
    final st = Paint()
      ..shader = shader
      ..strokeWidth = w * .092
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final j = p(.40, .515), u = p(.665, .285), l = p(.665, .735);
    cv.drawLine(p(.33, .245), p(.33, .755), st);
    cv.drawLine(j, u, st);
    cv.drawLine(j, l, st);
    final fill = Paint()..shader = shader;
    cv.drawCircle(u, w * .075, fill);
    cv.drawCircle(l, w * .075 - w * .092 * .24, st..strokeWidth = w * .092 * .48);
  }

  @override
  bool shouldRepaint(_KPainter o) => o.c != c;
}

// ─────────────── Componentes ───────────────

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.pad = const EdgeInsets.all(16), this.margin, this.color, this.border, this.radius = 16});
  final Widget child;
  final EdgeInsets pad;
  final EdgeInsets? margin;
  final Color? color, border;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      margin: margin,
      padding: pad,
      decoration: BoxDecoration(
        color: color ?? k.s1,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border ?? k.line),
      ),
      child: child,
    );
  }
}

enum BtnKind { primary, ghost, soft, danger }

class Btn extends StatelessWidget {
  const Btn(this.text, {super.key, this.onTap, this.icon, this.kind = BtnKind.soft, this.wide = false, this.small = false, this.busy = false});
  final String text;
  final VoidCallback? onTap;
  final KIconData? icon;
  final BtnKind kind;
  final bool wide, small, busy;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final off = onTap == null || busy;
    final (bg, fg, bd) = switch (kind) {
      BtnKind.primary => (k.accent, Colors.white, k.accent),
      BtnKind.ghost => (Colors.transparent, k.fg, k.line2),
      BtnKind.soft => (k.s2, k.fg, k.line),
      BtnKind.danger => (k.accentSoft, k.accent, k.accent.withValues(alpha: .35)),
    };
    final child = Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (busy)
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
      else if (icon != null)
        KIcon(icon, size: small ? 15 : 17, color: fg),
      if ((busy || icon != null) && text.isNotEmpty) SizedBox(width: small ? 6 : 8),
      if (text.isNotEmpty) Flexible(child: Text(tr(text), overflow: TextOverflow.ellipsis, style: ts(small ? 12.5 : 13.5, w: FontWeight.w600, c: fg))),
    ]);
    return Opacity(
      opacity: off && !busy ? .45 : 1,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 9 : 11), side: BorderSide(color: bd)),
        child: InkWell(
          onTap: off ? null : onTap,
          borderRadius: BorderRadius.circular(small ? 9 : 11),
          hoverColor: fg.withValues(alpha: .06),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: small ? 10 : 14, vertical: small ? 7 : 10),
            child: child,
          ),
        ),
      ),
    );
  }
}

class IconB extends StatelessWidget {
  const IconB(this.icon, {super.key, required this.tip, this.onTap, this.active = false, this.color, this.size = 34});
  final KIconData icon;
  final String tip;
  final VoidCallback? onTap;
  final bool active;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Tooltip(
      message: tr(tip),
      child: Material(
        color: active ? k.s2 : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: size,
            height: size,
            child: KIcon(icon, size: size * .58, color: color ?? (active ? k.fg : k.dim)),
          ),
        ),
      ),
    );
  }
}

/// Píldora de estado con punto de color.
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
    final c = color ?? k.dim;
    final w = Material(
      color: k.s1,
      shape: StadiumBorder(side: BorderSide(color: k.line)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) KIcon(icon, size: 13, color: c) else Dot(c),
            const SizedBox(width: 7),
            Text(tr(text), style: ts(11.5, w: FontWeight.w600, c: k.fg)),
          ]),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tr(tip!), child: w);
  }
}

class Dot extends StatelessWidget {
  const Dot(this.c, {super.key, this.size = 7});
  final Color c;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: .5), blurRadius: 6)]),
      );
}

/// Fila de ajuste: título, descripción y control a la derecha.
class SettingRow extends StatelessWidget {
  const SettingRow(this.title, {super.key, this.sub, this.trailing, this.onTap, this.icon});
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final KIconData? icon;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: Prefs.instance.dense ? 7 : 11, horizontal: 4),
        child: Row(children: [
          if (icon != null) ...[KIcon(icon, size: 18, color: k.dim), const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(title), style: body(context, 14, w: FontWeight.w600)),
              if (sub != null && sub!.isNotEmpty) ...[const SizedBox(height: 2), Text(tr(sub!), style: dim(context, 12.5))],
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      ),
    );
  }
}

/// Bloque de ajustes con etiqueta en estilo «// sección».
class Section extends StatelessWidget {
  const Section(this.title, this.children, {super.key, this.note});
  final String title;
  final String? note;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text('// ${tr(title).toUpperCase()}', style: label(context))),
          Panel(
            pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(),
                children[i],
              ],
            ]),
          ),
          if (note != null) Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text(tr(note!), style: dim(context, 12))),
        ]),
      );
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
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: k.s2, borderRadius: BorderRadius.circular(12), border: Border.all(color: k.line)),
            child: KIcon(icon, size: 20, color: k.dim),
          ),
          const SizedBox(height: 12),
          Text(tr(title), style: body(context, 14, w: FontWeight.w600), textAlign: TextAlign.center),
          if (sub != null) ...[const SizedBox(height: 4), Text(tr(sub!), style: dim(context, 12.5), textAlign: TextAlign.center)],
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
      builder: (ctx) => AlertDialog(
        title: Text(tr(title)),
        content: Text(tr(text)),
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
  if (d.year == y.year && d.month == y.month && d.day == y.day) return 'Ayer ${two(d.hour)}:${two(d.minute)}';
  return '${two(d.day)}/${two(d.month)}${d.year == n.year ? '' : '/${d.year % 100}'}';
}

const copyright = '© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED';


/// Aparición suave (desvanecido + desplazamiento corto). Se desactiva con «Reducir animaciones».
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.dy = 8, this.ms = 240});
  final Widget child;
  final double dy;
  final int ms;
  @override
  Widget build(BuildContext context) {
    if (Prefs.instance.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * dy), child: c)),
    );
  }
}

/// Fondo con la marca: un brillo del color de acento en la esquina, muy suave.
class BrandGlow extends StatelessWidget {
  const BrandGlow({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(.85, -.95),
          radius: 1.25,
          colors: [k.accent.withValues(alpha: k.dark ? .10 : .07), k.accent.withValues(alpha: 0)],
        ),
      ),
      child: child,
    );
  }
}

/// Firma de autoría con el icono de .lucxifvr_ (reconocimiento del creador).
class Signature extends StatelessWidget {
  const Signature({super.key, this.size = 11});
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(tr('hecho por '), style: mono(context, size, col: k.mute)),
      Image.asset('assets/author.png', width: size + 5, height: size + 5, color: k.fg, colorBlendMode: BlendMode.srcIn, filterQuality: FilterQuality.medium),
      const SizedBox(width: 4),
      Text('.lucxifvr', style: mono(context, size, col: k.fg, w: FontWeight.w600)),
      Text('_', style: mono(context, size, col: k.accent, w: FontWeight.w600)),
    ]);
  }
}
