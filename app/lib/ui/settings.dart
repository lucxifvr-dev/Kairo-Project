import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../actions/actions.dart' as act;
import '../ai/chain.dart';
import '../ai/types.dart';
import '../app_paths.dart';
import '../error_log.dart';
import '../net/arrive.dart';
import '../net/bridge.dart';
import '../net/client.dart' show ClientConn;
import '../net/device_kind.dart';
import '../net/host.dart' show hostHealth;
import '../net/pairing.dart';
import '../net/recovery.dart';
import '../net/stores.dart' show redactSensitive;
import '../notify.dart';
import '../prefs.dart';
import 'app.dart';
import 'day.dart' show Fade;
import 'desktop.dart' show HealthDialog, LogPanel;
import 'guard.dart';
import 'hotkey.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'mobile.dart' show ScanPage;
import 'pc.dart' show nextHour;
import 'settings_extra.dart';
import 'tray.dart' show KTray;

class _Sec {
  const _Sec(this.title, this.icon, this.build);
  final String title;
  final KIconData icon;
  final Widget Function(Session) build;
}

/// Para el buscador: (ajuste, apartado donde está).
const settingsIndex = <(String, String)>[
  ('Aspecto: platino, ónix o automático', 'General'), ('Tamaño de la app', 'General'), ('Color', 'General'), ('Idioma', 'General'), ('Atajo para abrir Kairo', 'General'),
  ('Reducir animaciones', 'General'), ('Atajos de texto', 'General'), ('Tono de las respuestas', 'Cómo te habla'), ('Tus instrucciones', 'Cómo te habla'), ('Avisos en el móvil', 'Cómo te habla'),
  ('No molestar', 'Cómo te habla'), ('Descansos', 'Cómo te habla'), ('Tu ciudad', 'Cómo te habla'), ('IAs y claves', 'IAs'), ('Spotify', 'IAs'), ('Límite diario de las IAs', 'IAs'),
  ('Memoria', 'Memoria'), ('Vincular un móvil', 'Seguridad'), ('PIN al abrir Kairo', 'Seguridad'), ('Registro de lo que hace Kairo', 'Seguridad'), ('Estado de la conexión', 'Seguridad'),
  ('Ocultar datos sensibles', 'Privacidad'), ('Borrar conversaciones antiguas', 'Privacidad'), ('Control de pantalla', 'Control de pantalla'), ('Copias de seguridad', 'Copias y datos'),
  ('Exportar las conversaciones', 'Copias y datos'), ('Empezar de cero', 'Copias y datos'), ('Buscar actualizaciones', 'Acerca de'),
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.s, {super.key, this.section = 'General', this.onSection, this.onIncognito, this.onGuide, this.only});
  final Session s;
  final String section;
  final ValueChanged<String>? onSection;
  final VoidCallback? onIncognito, onGuide;

  /// En el móvil: abrir directamente un apartado.
  final String? only;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Session get s => widget.s;
  String q = '';

  late final List<_Sec> secs = [
    _Sec('General', KI.sliders, (s) => const _General()),
    _Sec('Cómo te habla', KI.chat, _Talk.new),
    _Sec('IAs', KI.bolt, _Ais.new),
    _Sec('Memoria', KI.memory, _Memory.new),
    _Sec('Seguridad', KI.shield, _Security.new),
    _Sec('Privacidad', KI.eye, (s) => _Privacy(s, widget.onIncognito)),
    if (s.isHost) _Sec('Control de pantalla', KI.desktop, _Screen.new),
    if (!s.isHost) _Sec('Encender la PC', KI.power, _Power.new),
    if (!s.isHost) _Sec('Avisos', KI.bell, (s) => const _Notif()),
    _Sec('Copias y datos', KI.folder, _Data.new),
    _Sec('Acerca de', KI.info, (s) => _About(s, widget.onGuide)),
  ];

  @override
  Widget build(BuildContext context) => s.isHost ? _desk(context) : _phone(context);

  Widget _desk(BuildContext context) {
    final k = K.of(context);
    final cur = secs.where((x) => x.title == widget.section).firstOrNull ?? secs.first;
    final n = q.trim().toLowerCase();
    final hits = n.isEmpty ? const <(String, String)>[] : settingsIndex.where((x) => '${tr(x.$1)} ${tr(x.$2)}'.toLowerCase().contains(n)).take(9).toList();
    Widget nav(String t, KIconData i, bool on, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Material(
            color: on ? k.q2 : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: f,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(children: [
                  KTile(i),
                  const SizedBox(width: 11),
                  Expanded(child: Text(tr(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: on ? FontWeight.w600 : FontWeight.w400, c: k.fg))),
                ]),
              ),
            ),
          ),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        width: 290,
        decoration: BoxDecoration(color: k.dark ? const Color(0x0E96AEE6) : const Color(0x0E1A2642), border: Border(right: BorderSide(color: k.line))),
        padding: const EdgeInsets.fromLTRB(14, 76, 13, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 34,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(color: k.q, borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              KIcon(KI.search, size: 16, color: k.mute),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  style: ts(14, c: k.fg),
                  onChanged: (v) => setState(() => q = v),
                  decoration: InputDecoration(hintText: tr('Buscar'), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              if (n.isEmpty)
                for (final x in secs) nav(x.title, x.icon, x == cur, () => widget.onSection?.call(x.title))
              else if (hits.isEmpty)
                Padding(padding: const EdgeInsets.all(12), child: KText('No hay nada con ese nombre', style: ts(13, c: k.mute)))
              else
                for (final h in hits) nav(h.$1, secs.firstWhere((x) => x.title == h.$2, orElse: () => secs.first).icon, false, () => widget.onSection?.call(h.$2)),
            ]),
          ),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (_, c) {
          final m = ((c.maxWidth - 760) / 2).clamp(28.0, 2000.0);
          return AnimatedSwitcher(
            duration: motionOn ? const Duration(milliseconds: 180) : Duration.zero,
            layoutBuilder: (a, b) => Stack(fit: StackFit.expand, children: [...b, ?a]),
            child: Fade(key: ValueKey(cur.title), from: 56, child: ListView( padding: EdgeInsets.fromLTRB(m, 88, m, 40), children: [
              Padding(padding: const EdgeInsets.only(bottom: 20), child: KText(cur.title, style: display(context, 30))),
              cur.build(s),
            ])),
          );
        }),
      ),
    ]);
  }

  Widget _phone(BuildContext context) {
    final one = secs.where((x) => x.title == widget.only).firstOrNull;
    if (one != null) return phonePage(context, one.title, one.build(s));
    return phonePage(
      context,
      'Ajustes',
      Glass(
        radius: 20,
        pad: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          for (final (i, x) in secs.indexed)
            PhoneRow(x.icon, x.title, last: i == secs.length - 1, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => phonePage(ctx, x.title, x.build(s))))),
        ]),
      ),
    );
  }
}

/// Página del móvil: volver, título grande y contenido que se desplaza.
Widget phonePage(BuildContext context, String title, Widget child, {Widget? action, bool scroll = true}) => Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              if (Navigator.of(context).canPop()) IconB(KI.arrowBack, tip: 'Volver', size: 40, iconSize: 20, fill: true, onTap: () => Navigator.pop(context)),
              const Spacer(),
              ?action,
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 16), child: KText(title, style: display(context, 32))),
          Expanded(child: scroll ? ListView(padding: EdgeInsets.fromLTRB(16, 2, 16, 30 + MediaQuery.paddingOf(context).bottom), children: [child]) : child),
        ]),
      ),
    );

/// Fila grande del móvil con su icono en baldosa y flecha.
class PhoneRow extends StatelessWidget {
  const PhoneRow(this.icon, this.title, {super.key, this.sub, required this.onTap, this.last = false, this.plain = false});
  final KIconData icon;
  final String title;
  final String? sub;
  final VoidCallback onTap;
  final bool last, plain;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return RowTap(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: last ? Colors.transparent : k.line))),
        child: Row(children: [
          if (plain) KIcon(icon, size: 23, color: k.act) else KTile(icon, size: 32, iconSize: 19, radius: 9),
          SizedBox(width: plain ? 16 : 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(tr(title), style: ts(16, c: k.fg, h: 1.3)),
              if ((sub ?? '').isNotEmpty) Text(tr(sub!), style: ts(13, c: k.mute)),
            ]),
          ),
          if (!plain) KIcon(KI.chevronRight, size: 16, color: k.mute),
        ]),
      ),
    );
  }
}

Widget _offline(BuildContext context) => Section('', [SettingRow('Disponible con la PC conectada', icon: KI.cloudOff)]);

/// Texto gris a la derecha de una fila.
Widget _val(BuildContext context, String t, [double size = 14]) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: Text(tr(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, c: K.of(context).mute)));

Widget _redPill(BuildContext context, String t, VoidCallback f) => Btn(t, small: true, kind: BtnKind.danger, onTap: f);

/// Tarjeta grande con icono, título y botón.
class _Hero extends StatelessWidget {
  const _Hero(this.icon, this.title, this.sub, this.button, this.on, {this.size = 19});
  final KIconData icon;
  final String title, sub, button;
  final void Function(BuildContext) on;
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Glass(
      radius: 18,
      pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      margin: const EdgeInsets.only(bottom: 22),
      child: Row(children: [
        KTile(icon, size: 52, iconSize: 28, radius: 14),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(title), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, w: FontWeight.w600, c: k.fg, ls: -size * .02)),
            Text(tr(sub), style: ts(13, c: k.mute)),
          ]),
        ),
        const SizedBox(width: 12),
        Builder(builder: (bc) => Btn(button, onTap: () => on(bc))),
      ]),
    );
  }
}

// ─────────────── General ───────────────

/// Copia la carpeta de datos a Documentos/Kairo/antes_de_restablecer_<fecha> y la vacía, salvo los móviles vinculados.
Future<String> factoryReset() async {
  final sep = Platform.pathSeparator;
  final src = Directory('$appDataBase${sep}Kairo');
  if (!src.existsSync()) return 'No hay datos que restablecer';
  final n = DateTime.now();
  final dst = Directory('$userHome${sep}Documents${sep}Kairo${sep}antes_de_restablecer_${n.year}${n.month.toString().padLeft(2, '0')}${n.day.toString().padLeft(2, '0')}_${n.hour}${n.minute}');
  try {
    dst.createSync(recursive: true);
    for (final e in src.listSync(recursive: true, followLinks: false)) {
      final rel = e.path.substring(src.path.length);
      if (e is Directory) {
        Directory('${dst.path}$rel').createSync(recursive: true);
      } else if (e is File) {
        File('${dst.path}$rel').parent.createSync(recursive: true);
        e.copySync('${dst.path}$rel');
      }
    }
    // Se conservan los móviles vinculados (si no, habría que volver a escanear el QR).
    for (final e in src.listSync(followLinks: false)) {
      final name = e.path.split(sep).last;
      if (name == 'devices.json' || name == 'boot.txt') continue;
      try {
        e.deleteSync(recursive: true);
      } catch (_) {}
    }
    return 'Copia guardada en ${dst.path}. Kairo se cerrará.';
  } catch (_) {
    return 'No se pudo restablecer (no se borró nada importante)';
  }
}

/// Editor de atajos de texto: una línea por atajo, «nombre = frase».
Future<void> _editSnippets(BuildContext context) async {
  final p = Prefs.instance;
  final ctl = TextEditingController(text: p.snippets.entries.map((e) => '${e.key} = ${e.value}').join('\n'));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => KDialog(
      icon: KI.pencil,
        title: const KText('Atajos de texto'),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          KText('Uno por línea: «nombre = frase». Luego escribes /nombre y se envía la frase.', style: dim(ctx, 13.5)),
          const SizedBox(height: 12),
          TextField(controller: ctl, autofocus: true, minLines: 5, maxLines: 12, decoration: InputDecoration(hintText: tr('trabajo = Pon el volumen al 20 % y abre el correo'))),
        ]),
      ),
      actions: [Btn('Cancelar', onTap: () => Navigator.pop(ctx, false)), Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true))],
    ),
  );
  if (ok != true) return;
  final m = <String, String>{};
  for (final l in ctl.text.split('\n')) {
    final i = l.indexOf('=');
    if (i <= 0) continue;
    final k = l.substring(0, i).trim().toLowerCase().replaceAll('/', ''), v = l.substring(i + 1).trim();
    if (RegExp(r'^[a-z0-9ñ_-]{1,20}$').hasMatch(k) && v.isNotEmpty && v.length <= 1000) m[k] = v;
  }
  await p.setSnippets(m);
}

/// Selector de color propio: muestras y código hexadecimal.
Future<void> _pickColor(BuildContext context) async {
  const swatches = [0xFFA9C3FF, 0xFF8FB2FF, 0xFF7FD3F0, 0xFF8FD8CC, 0xFFA9DDA0, 0xFFE8DC8C, 0xFFE2C48F, 0xFFF0B08A, 0xFFE6A1AE, 0xFFD9A7E0, 0xFFB9B2F2, 0xFFE6EBF5];
  final ctl = TextEditingController(text: Prefs.instance.customAccent.toRadixString(16).substring(2).toUpperCase());
  final c = await showDialog<int>(
    context: context,
    builder: (ctx) => KDialog(
      icon: KI.palette,
        title: const KText('Tu color'),
      content: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(spacing: 14, runSpacing: 14, children: [
            for (final sw in swatches)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(onTap: () => Navigator.pop(ctx, sw), child: Container(width: 34, height: 34, decoration: BoxDecoration(color: Color(sw), shape: BoxShape.circle))),
              ),
          ]),
          const SizedBox(height: 18),
          TextField(controller: ctl, decoration: const InputDecoration(prefixText: '#  ', hintText: 'A9C3FF'), maxLength: 6, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null),
        ]),
      ),
      actions: [
        Btn('Cancelar', onTap: () => Navigator.pop(ctx)),
        Btn('Usar', kind: BtnKind.primary, onTap: () {
          final v = int.tryParse(ctl.text.trim(), radix: 16);
          Navigator.pop(ctx, v == null || ctl.text.trim().length != 6 ? null : 0xFF000000 | v);
        }),
      ],
    ),
  );
  if (c == null) return;
  K.setCustom(Color(c));
  await Prefs.instance.setCustomAccent(c);
}

class _General extends StatelessWidget {
  const _General();

  Widget _look(BuildContext context, String name, Color top, Color low, bool dark, bool on, VoidCallback f) {
    final k = K.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: f,
        child: Column(children: [
          Container(
            width: 92,
            height: 60,
            foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(11), border: Border.all(color: on ? Colors.transparent : k.q2)),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), boxShadow: [if (on) BoxShadow(color: k.accent, spreadRadius: 3)]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(children: [
                Positioned.fill(child: ColoredBox(color: top)),
                Positioned(left: 0, right: 0, top: 30, bottom: 0, child: ColoredBox(color: low)),
                const Positioned(left: 0, right: 0, top: 29, height: 2, child: ColoredBox(color: Color(0xFF8FB2FF))),
                Positioned(left: 22, width: 48, top: 24, height: 12, child: DecoratedBox(decoration: BoxDecoration(color: dark ? const Color(0xFFC3CCE0) : Colors.white, borderRadius: BorderRadius.circular(6)))),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text(tr(name), style: ts(12.5, w: on ? FontWeight.w600 : FontWeight.w400, c: k.fg)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Prefs.instance;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final k = K.of(context);
        final phone = MediaQuery.sizeOf(context).width < 600;
        final looks = Wrap(spacing: phone ? 13 : 20, runSpacing: 14, children: [
          _look(context, 'Platino', const Color(0xFFDFE5EE), const Color(0xFFF6F8FC), false, p.themeKey == 'light', () => p.setThemeKey('light')),
          _look(context, 'Ónix', const Color(0xFF0A0D14), const Color(0xFF171D2A), true, p.themeKey == 'dark', () => p.setThemeKey('dark')),
          _look(context, 'Automático', const Color(0xFFDFE5EE), const Color(0xFF171D2A), false, p.themeKey == 'hour', () => p.setThemeKey('hour')),
        ]);
        final lookText = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KText('Aspecto', style: ts(14.5, w: FontWeight.w500, c: k.fg)),
          KText('Automático pasa de platino a ónix al caer la tarde', style: ts(12.5, c: k.mute)),
        ]);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Glass(
            radius: 16,
            pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            margin: const EdgeInsets.only(bottom: 22),
            child: phone ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [lookText, const SizedBox(height: 16), looks]) : Row(children: [Expanded(child: lookText), looks]),
          ),
          Section('', [
            SettingRow('Tamaño de la app', trailing: Seg<double>(const [(.7, '70'), (.8, '80'), (.9, '90'), (1.0, '100'), (1.1, '110'), (1.25, '125')], p.uiScale, p.setUiScale)),
            SettingRow('Tamaño del texto', trailing: Seg<double>(const [(.8, 'XS'), (.9, 'S'), (1.0, 'M'), (1.15, 'L'), (1.3, 'XL')], p.textScale, p.setScale)),
            SettingRow('Color',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final i in [0, 1, 2, 3, 4, if (p.palette > 4) p.palette])
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Tooltip(
                        message: tr(K.palettes[i].$1),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => p.setPalette(i),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: k.dark ? K.palettes[i].$2 : K.palettes[i].$3,
                                boxShadow: [if (p.palette == i) BoxShadow(color: k.dark ? K.palettes[i].$2 : K.palettes[i].$3, spreadRadius: 4), if (p.palette == i) BoxShadow(color: k.s1, spreadRadius: 2)],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                ])),
            SettingRow('Alto contraste', trailing: KSw(value: p.contrast, onChanged: p.setContrast)),
            SettingRow('Reducir animaciones', trailing: KSw(value: p.reduceMotion, onChanged: p.setReduceMotion)),
          ]),
          Section('', [
            SettingRow('Tu nombre',
                trailing: SizedBox(
                  width: 180,
                  child: TextFormField(
                    initialValue: p.userName,
                    textAlign: TextAlign.right,
                    style: ts(14, c: k.fg),
                    onChanged: p.setUserName,
                    decoration: InputDecoration(hintText: tr('Sin poner'), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero),
                  ),
                )),
            SettingRow('Idioma', trailing: Sel<String>(const [('es', 'Español'), ('en', 'English')], p.lang, p.setLang)),
            if (Platform.isWindows)
              SettingRow('Atajo para abrir Kairo',
                  sub: 'Desde cualquier programa',
                  trailing: StatefulBuilder(
                    builder: (ctx, set) => PopupMenuButton<String>(
                      tooltip: '',
                      borderRadius: BorderRadius.circular(15),
                      position: PopupMenuPosition.under,
                      onSelected: (v) async {
                        await Hotkey.set(v);
                        set(() {});
                      },
                      itemBuilder: (_) => [for (final o in Hotkey.options) PopupMenuItem(value: o.$1, height: 36, child: Text(o.$2.replaceAll(' + ', ' '), style: ts(14, c: k.fg)))],
                      child: IgnorePointer(child: Btn(Hotkey.options.firstWhere((o) => o.$1 == Hotkey.current(), orElse: () => Hotkey.options.first).$2.replaceAll(' + ', ' '), small: true, onTap: () {})),
                    ),
                  )),
            SettingRow('Sonidos suaves', sub: 'Al enviar, al terminar y al pedir permiso', trailing: KSw(value: p.sounds, onChanged: p.setSounds)),
          ]),
          Section('Más', [
            SettingRow('Atajos de texto', sub: p.snippets.isEmpty ? 'Escribe /atajo y se cambia por tu frase' : p.snippets.keys.map((k) => '/$k').join(', '), trailing: Btn('Cambiar', small: true, onTap: () => _editSnippets(context))),
            SettingRow('Un color tuyo', trailing: Btn('Elegir', small: true, onTap: () => _pickColor(context))),
            SettingRow('Usar el color del sistema', trailing: KSw(value: p.palette == K.systemIndex, onChanged: (v) => p.setPalette(v ? K.systemIndex : 0))),
            SettingRow('Seguir el tema del sistema', trailing: KSw(value: p.themeKey == 'system', onChanged: (v) => p.setThemeKey(v ? 'system' : 'dark'))),
            SettingRow('Listas más juntas', sub: 'Caben más cosas en pantalla', trailing: KSw(value: p.dense, onChanged: p.setDense)),
          ]),
          if (Platform.isAndroid) const _AltIcon(),
        ]);
      },
    );
  }
}

// ─────────────── Cómo te habla ───────────────

class _Talk extends StatefulWidget {
  const _Talk(this.s);
  final Session s;
  @override
  State<_Talk> createState() => _TalkState();
}

class _TalkState extends State<_Talk> with HostPrefs {
  @override
  Session get session => widget.s;
  final custom = TextEditingController(), city = TextEditingController();
  Timer? _save;
  bool filled = false;

  @override
  void dispose() {
    if (_save?.isActive == true) {
      _save!.cancel();
      unawaited(session.client.call('settings_set', {'key': 'custom', 'value': custom.text.trim()}).then((_) {}, onError: (Object _) {}));
    }
    custom.dispose();
    city.dispose();
    super.dispose();
  }

  Widget _t(String title, String key, {String? sub, bool def = false}) => SettingRow(title, sub: sub, trailing: KSw(value: (prefs![key] as bool?) ?? def, onChanged: (v) => setPref(key, v)));

  Widget _hour(String key, String def) => Sel<String>([for (var h = 0; h < 24; h++) for (final m in const ['00', '30']) ('${h.toString().padLeft(2, '0')}:$m', '${h.toString().padLeft(2, '0')}:$m')],
      '${prefs![key] ?? def}'.isEmpty ? def : '${prefs![key] ?? def}', (v) => setPref(key, v));

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    if (p == null) return widget.s.online ? const LinearProgressIndicator(minHeight: 2) : _offline(context);
    if (!filled) {
      custom.text = '${p['custom'] ?? ''}';
      city.text = '${p['city'] ?? ''}';
      filled = true;
    }
    final k = K.of(context);
    final tone = '${p['tone']}', bed = '${p['bedtime'] ?? ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Section('Respuestas', [
        SettingRow('Tono', trailing: Seg<String>(const [('amable', 'Normal'), ('breve', 'Breve'), ('profesor', 'Detallado')], tone, (v) => setPref('tone', v))),
        SettingRow('Enséñame a hacerlo', sub: 'No hace nada por ti: te guía paso a paso', trailing: KSw(value: tone == 'ensename', onChanged: (v) => setPref('tone', v ? 'ensename' : 'breve'))),
        if (!Platform.isAndroid)
          ListenableBuilder(listenable: Prefs.instance, builder: (_, __) => SettingRow('Leer en voz alta', trailing: KSw(value: Prefs.instance.speakReplies, onChanged: Prefs.instance.setSpeakReplies))),
      ]),
      Padding(padding: const EdgeInsets.only(left: 18, bottom: 9), child: KText('Tus instrucciones', style: label(context))),
      Glass(
        radius: 16,
        margin: const EdgeInsets.only(bottom: 22),
        child: TextField(
          controller: custom,
          minLines: 2,
          maxLines: 8,
          maxLength: 2000,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          style: ts(14.5, c: k.fg, h: 1.5),
          decoration: InputDecoration(
            hintText: tr('Por ejemplo: háblame de tú y sin tecnicismos'),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          ),
          // Se guarda solo al dejar de escribir.
          onChanged: (v) {
            _save?.cancel();
            _save = Timer(const Duration(milliseconds: 900), () => setPref('custom', v.trim()));
          },
        ),
      ),
      Section('Avisos en el móvil', [
        _t('Resumen de hoy', 'morning', sub: 'Al encender la PC', def: true),
        _t('Salud de la PC', 'healthAlerts', sub: Hardware.kind == DeviceKind.laptop ? 'Disco lleno, batería baja o calor' : 'Disco lleno, calor o poca memoria', def: true),
        _t('Alguien desbloquea la PC', 'alertUnlock', def: true),
        _t('No molestar', 'dnd', sub: 'De ${p['dndFrom'] ?? '23:00'} a ${p['dndTo'] ?? '07:00'}'),
        if (p['dnd'] == true)
          SettingRow('Horas de silencio', trailing: Row(mainAxisSize: MainAxisSize.min, children: [_hour('dndFrom', '23:00'), Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('a', style: dim(context, 14))), _hour('dndTo', '07:00')])),
      ]),
      Section('Descansos', [
        _t('Descanso visual', 'eyeBreak', sub: 'Cada 20 minutos'),
        _t('Beber agua', 'water'),
        _t('Corregir la postura', 'posture', sub: 'Cada 45 minutos'),
        SettingRow('Hora de dormir',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (bed.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 12), child: _hour('bedtime', '23:30')),
              KSw(value: bed.isNotEmpty, onChanged: (v) => setPref('bedtime', v ? '23:30' : '')),
            ])),
        SettingRow('Apagar la PC si nadie la usa de madrugada',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (p['nightOff'] == true) Padding(padding: const EdgeInsets.only(right: 12), child: _hour('nightOffAt', '01:00')),
              KSw(value: p['nightOff'] == true, onChanged: (v) => setPref('nightOff', v)),
            ])),
      ]),
      Section('Más', note: 'Todo se comprueba en esta PC, sin servicios de pago.', [
        SettingRow('Tu ciudad', sub: 'Para el tiempo de la pantalla de inicio',
            trailing: SizedBox(
              width: 220,
              child: TextField(
                controller: city,
                maxLength: 80,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                decoration: InputDecoration(hintText: tr('Escríbela y pulsa Intro')),
                onSubmitted: (v) async {
                  await setPref('city', v.trim());
                  await widget.s.pc.refreshDay();
                  if (context.mounted) toast(context, 'Ciudad guardada');
                },
              ),
            )),
        _t('Resumen del día', 'dailySummary', sub: 'A las 21:30'),
        _t('Resumen de la semana', 'weekly', sub: 'Los lunes', def: true),
        _t('Callar los avisos en las presentaciones', 'presentAuto', sub: 'Con algo a pantalla completa, solo llegan al móvil', def: true),
        _t('Avisar si se cae internet', 'netAlerts', def: true),
        _t('Avisar de programas nuevos', 'secAlerts', sub: 'Instalados o que arrancan con Windows', def: true),
        _t('Avisar de aparatos nuevos en tu wifi', 'lanAlerts'),
        if (Hardware.kind == DeviceKind.laptop) _t('Ahorrar al desenchufar el portátil', 'saverOnUnplug'),
        SettingRow('Respuestas de tipo terminal', sub: 'Secas y al grano, para quien lo prefiera', trailing: KSw(value: tone == 'hacker', onChanged: (v) => setPref('tone', v ? 'hacker' : 'breve'))),
      ]),
    ]);
  }
}

// ─────────────── IAs ───────────────

class _Ais extends StatelessWidget {
  const _Ais(this.s);
  final Session s;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.isHost)
          ProvidersPanel(s)
        else
          Section('', [const SettingRow('Se configuran en la PC', sub: 'Las claves se guardan cifradas y se copian al móvil para responder con la PC apagada.')]),
        _Budget(s),
        if (s.online) _Compare(s),
        if (s.online) SpotifySection(s),
      ]);
}

/// De dónde sale cada clave.
const aiLinks = {
  'gemini': 'aistudio.google.com/apikey',
  'groq': 'console.groq.com/keys',
  'mistral': 'console.mistral.ai/api-keys',
  'openrouter': 'openrouter.ai/keys',
  'nvidia': 'build.nvidia.com',
  'cohere': 'dashboard.cohere.com/api-keys',
  'zai': 'z.ai/manage-apikey/apikey-list',
  'cloudflare': 'dash.cloudflare.com',
  'ollama': 'ollama.com',
};

const _aiHelp = {
  'openrouter': 'Usa los modelos que acaban en «:free».',
  'cohere': 'Vale la clave «Trial», para uso personal.',
  'cloudflare': 'En AI, Workers AI, Use REST API: hacen falta la clave y el ID de cuenta.',
  'pollinations': 'No necesita clave. Da una respuesta cada 45 segundos y tus mensajes pasan por pollinations.ai.',
  'ollama': 'Funciona dentro de esta PC, sin clave ni internet.',
};

void openWeb(String url) {
  final u = url.startsWith('http') ? url : 'https://$url';
  if (Platform.isWindows) {
    Process.run('rundll32', ['url.dll,FileProtocolHandler', u]);
  } else if (!Platform.isAndroid) {
    Process.run(Platform.isMacOS ? 'open' : 'xdg-open', [u]);
  }
}

class ProvidersPanel extends StatefulWidget {
  const ProvidersPanel(this.s, {super.key});
  final Session s;
  @override
  State<ProvidersPanel> createState() => _ProvidersPanelState();
}

class _ProvidersPanelState extends State<ProvidersPanel> with HostPrefs {
  @override
  Session get session => widget.s;
  final ctl = <String, TextEditingController>{};
  final models = <String, List<String>>{};
  final sel = <String, String?>{};
  final msg = <String, String>{};
  final busy = <String>{};
  String? open;
  AiChain get ch => widget.s.host!.chain;

  @override
  void initState() {
    super.initState();
    () async {
      for (final c in ch.cfgs.value) {
        sel[c.id] = await ch.getModel(c.id);
      }
      if (mounted) setState(() {});
    }();
  }

  @override
  void dispose() {
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(String id) => ctl.putIfAbsent(id, TextEditingController.new);

  Future<void> _do(String id, Future<String> Function() f) async {
    setState(() => busy.add(id));
    try {
      final r = await f();
      if (mounted) setState(() => msg[id] = r);
    } on AiError catch (e) {
      if (mounted) setState(() => msg[id] = e.friendly);
    } catch (e) {
      if (mounted) setState(() => msg[id] = 'No se pudo (${e.runtimeType})');
    }
    if (mounted) setState(() => busy.remove(id));
  }

  static bool _ok(ProviderState? s) => const {'Disponible', 'Solo texto'}.contains(s?.status);

  /// Estado en una palabra y su color (null = gris normal).
  (String, Color?) _word(K k, ProviderCfg c, ProviderState? s) {
    if (!c.enabled) return ('Apagada', null);
    return switch (s?.status ?? 'Sin configurar') {
      'Disponible' || 'Solo texto' => ('Lista', null),
      'Comprobando…' => ('Probando', null),
      'Sin comprobar' => ('Sin probar', null),
      'Sin configurar' => ('Sin clave', null),
      'En espera (servicio saturado)' || 'Error temporal' => ('Saturada', k.amber),
      'En espera (límite alcanzado)' => ('Descansando', k.amber),
      'Sin respuesta' => ('No responde', k.amber),
      final x => (x, k.bad),
    };
  }

  static String _short(String? m) => (m ?? '').split('/').last.replaceAll(':free', '');

  void _first(String id) {
    // Sube la elegida hasta el primer puesto.
    for (var i = ch.cfgs.value.indexWhere((c) => c.id == id); i > 0; i--) {
      ch.move(id, -1);
    }
  }

  Future<void> _pick(BuildContext bc, List<ProviderCfg> l) async {
    final b = bc.findRenderObject() as RenderBox, o = Overlay.of(bc).context.findRenderObject() as RenderBox;
    final p = b.localToGlobal(Offset(0, b.size.height + 4), ancestor: o);
    final k = K.of(bc);
    final v = await showMenu<String>(
      context: bc,
      position: RelativeRect.fromLTRB(p.dx, p.dy, o.size.width - p.dx - b.size.width, 0),
      items: [for (final c in l) PopupMenuItem(value: c.id, height: 38, child: Text(c.name, style: ts(14, c: k.fg)))],
    );
    if (v != null) _first(v);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<ProviderCfg>>(
        valueListenable: ch.cfgs,
        builder: (_, l, __) => ValueListenableBuilder<Map<String, ProviderState>>(
          valueListenable: ch.states,
          builder: (context, st, __) {
            final ready = l.where((c) => c.enabled && _ok(st[c.id])).toList();
            final now = ready.firstOrNull;
            final rest = [for (final c in l) if (c != now) c];
            final ms = now == null ? 0 : st[now.id]?.avgMs ?? 0;
            final hero = now == null
                ? _Hero(KI.bolt, 'Ninguna IA lista', 'Añade una clave gratis y Kairo empieza a responder', 'Añadir una', (_) => _addKey(context, l))
                : _Hero(KI.bolt, now.name, ms > 0 ? 'Responde ahora, en ${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} segundos de media' : 'Responde ahora', 'Cambiar', (bc) => _pick(bc, ready));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GestureDetector(onTap: now == null ? null : () => setState(() => open = open == now.id ? null : now.id), child: hero),
              if (now != null && open == now.id) Section('', [_detail(context, now, st[now.id], l)]),
              Section('Si no puede, siguen estas', note: 'Todas son gratis. Sin internet responde la IA local de esta PC. Toca una para cambiar su clave o su modelo.', [
                for (final (i, c) in rest.indexed) _row(context, i + 2, c, st[c.id], l),
              ]),
              if (prefs != null)
                Section('', [
                  SettingRow('Elegir según la tarea', sub: 'La más rápida para preguntas, la que ve imágenes para la pantalla', trailing: KSw(value: prefs!['smartRoute'] == true, onChanged: (v) => setPref('smartRoute', v))),
                  SettingRow('Claves', trailing: Btn('Añadir una', small: true, onTap: () => _addKey(context, l))),
                  SettingRow('Usar la IA local si fallan todas', sub: 'Arranca Ollama, si lo tienes instalado', trailing: KSw(value: prefs!['ollamaAuto'] == true, onChanged: (v) => setPref('ollamaAuto', v))),
                  SettingRow('Probar todas ahora', sub: msg['*'] ?? '', trailing: Btn('Probar', small: true, busy: busy.contains('*'), onTap: () => _do('*', () async {
                        final r = await ch.checkAll(full: true);
                        return '${r.values.where((x) => x == 'Disponible').length} de ${r.length} responden y pueden hacer cosas en la PC';
                      }))),
                ]),
            ]);
          },
        ),
      );

  Future<void> _addKey(BuildContext context, List<ProviderCfg> l) async {
    final k = K.of(context);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => KDialog(
        icon: KI.key,
        title: const KText('¿De qué IA tienes la clave?'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: KList([
              for (final c in l.where((c) => c.needsKey))
                SettingRow(c.name, sub: aiLinks[c.id], onTap: () => Navigator.pop(ctx, c.id), trailing: KIcon(KI.chevronRight, size: 16, color: k.mute)),
            ]),
          ),
        ),
        actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
      ),
    );
    if (v != null) setState(() => open = v);
  }

  Widget _row(BuildContext context, int n, ProviderCfg c, ProviderState? s, List<ProviderCfg> all) {
    final k = K.of(context);
    final (word, col) = _word(k, c, s);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RowTap(
        onTap: () => setState(() => open = open == c.id ? null : c.id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              SizedBox(width: 18, child: Text('$n', style: ts(13, c: k.mute))),
              const SizedBox(width: 12),
              SizedBox(width: 130, child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: FontWeight.w500, c: k.fg))),
              const SizedBox(width: 16),
              Expanded(child: Text(_short(sel[c.id]), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, c: k.mute))),
              Tooltip(message: s?.note ?? '', child: Text(tr(word), style: ts(13, w: col == null ? FontWeight.w400 : FontWeight.w500, c: col ?? k.mute))),
              const SizedBox(width: 16),
              KSw(value: c.enabled, onChanged: (v) => ch.setEnabled(c.id, v)),
            ]),
          ),
        ),
      ),
      if (open == c.id) _detail(context, c, s, all),
    ]);
  }

  Widget _detail(BuildContext context, ProviderCfg c, ProviderState? s, List<ProviderCfg> all) {
    final k = K.of(context);
    final list = models[c.id] ?? const <String>[], i = all.indexOf(c);
    Future<String> best(String pre) async {
      final r = await ch.autoPick(c.id, (t) {
        if (mounted) setState(() => msg[c.id] = t);
      });
      sel[c.id] = await ch.getModel(c.id);
      return '$pre$r';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if ((s?.note ?? '').isNotEmpty || _aiHelp[c.id] != null)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text([if ((s?.note ?? '').isNotEmpty) s!.note, ?_aiHelp[c.id]].join('\n'), style: ts(13, c: k.mute, h: 1.5))),
        if (c.needsKey) ...[
          Row(children: [
            Expanded(child: TextField(controller: _c(c.id), obscureText: true, decoration: InputDecoration(hintText: tr('Pega aquí la clave. Se guarda cifrada.')))),
            const SizedBox(width: 10),
            Btn('Guardar', kind: BtnKind.primary, height: 36, busy: busy.contains(c.id), onTap: () => _do(c.id, () async {
                  final key = _c(c.id).text.trim();
                  if (key.isEmpty || key.length > 300) return 'La clave está vacía o no es válida';
                  await ch.setKey(c.id, key);
                  _c(c.id).clear();
                  return best('Clave guardada. ');
                })),
          ]),
          const SizedBox(height: 10),
        ],
        if (c.needsAccount) ...[
          Row(children: [
            Expanded(child: TextField(controller: _c('${c.id}_acct'), decoration: InputDecoration(hintText: tr('ID de cuenta')))),
            const SizedBox(width: 10),
            Btn('Guardar', height: 36, onTap: () => _do(c.id, () async {
                  await ch.setAccount(c.id, _c('${c.id}_acct').text.trim());
                  if (!await ch.hasKey(c.id)) return 'ID de cuenta guardado. Ahora pega la clave.';
                  return best('ID de cuenta guardado. ');
                })),
          ]),
          const SizedBox(height: 10),
        ],
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (aiLinks[c.id] != null) Btn(c.needsKey ? 'Conseguir la clave' : 'Abrir su web', small: true, onTap: () => openWeb(aiLinks[c.id]!)),
          Btn('Elegir el mejor modelo', small: true, onTap: () => _do(c.id, () => best(''))),
          Btn('Probar', small: true, busy: busy.contains('${c.id}!'), onTap: () => _do('${c.id}!', () async {
                final st = await ch.check(c.id, full: true);
                setState(() => msg[c.id] = 'Resultado: $st');
                return '';
              })),
          if (list.isEmpty)
            Btn('Ver modelos', small: true, onTap: () => _do(c.id, () async {
                  models[c.id] = await ch.listModels(c.id);
                  return '${models[c.id]!.length} modelos. Elige uno en la lista.';
                }))
          else
            Sel<String>([for (final m in list) (m, m)], sel[c.id] ?? list.first, (v) async {
              setState(() => sel[c.id] = v);
              await ch.setModel(c.id, v);
            }),
          if (i > 0) Btn('Subir', small: true, onTap: () => ch.move(c.id, -1)),
          if (i < all.length - 1) Btn('Bajar', small: true, onTap: () => ch.move(c.id, 1)),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(tr([if ((msg[c.id] ?? '').isNotEmpty) msg[c.id]!, 'Hoy ${s?.today ?? 0}, este mes ${s?.month ?? 0}${s?.tools == true ? '. Puede hacer cosas en la PC' : ''}'].join('\n')), style: ts(13, c: k.mute, h: 1.5)),
        ),
      ]),
    );
  }
}

class _Budget extends StatefulWidget {
  const _Budget(this.s);
  final Session s;
  @override
  State<_Budget> createState() => _BudgetState();
}

class _BudgetState extends State<_Budget> {
  final ctl = TextEditingController();
  bool block = false, loaded = false;
  String info = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = await widget.s.client.budgetGet();
      final n = (b['limit'] as num?) ?? 0;
      ctl.text = n == 0 ? '' : '$n';
      block = b['block'] == true;
      info = '${b['info'] ?? ''}';
      loaded = true;
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final t = ctl.text.trim(), n = t.isEmpty ? 0 : int.tryParse(t);
    if (n == null || n < 0 || n > 100000000) return toast(context, 'Escribe un número válido');
    try {
      await widget.s.client.budgetSet(n, block);
      await _load();
      if (mounted) toast(context, 'Guardado');
    } catch (_) {
      if (mounted) toast(context, 'No se pudo guardar');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return widget.s.online ? const SizedBox.shrink() : _offline(context);
    return Section('Límite diario', note: info, [
      SettingRow('Tokens al día', sub: 'Te avisa al 80 % y al llegar',
          trailing: SizedBox(width: 150, child: TextField(controller: ctl, keyboardType: TextInputType.number, textAlign: TextAlign.right, decoration: InputDecoration(hintText: tr('Sin límite')), onSubmitted: (_) => _save()))),
      SettingRow('Parar las IAs al llegar', trailing: KSw(value: block, onChanged: (v) {
        setState(() => block = v);
        _save();
      })),
    ]);
  }
}

/// La misma pregunta a dos IAs, para elegir cuál te gusta más.
class _Compare extends StatefulWidget {
  const _Compare(this.s);
  final Session s;
  @override
  State<_Compare> createState() => _CompareState();
}

class _CompareState extends State<_Compare> {
  final q = TextEditingController();
  List<Map<String, dynamic>>? answers;
  bool busy = false;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (q.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      answers = [for (final a in (await widget.s.client.call('ai_compare', {'text': q.text.trim()})).payload['answers'] as List) Map<String, dynamic>.from(a as Map)];
    } catch (e) {
      if (mounted) toast(context, '$e'.contains('need_two') ? 'Hacen falta dos IAs listas' : 'No se pudo comparar');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Section('Comparar dos IAs', [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Expanded(child: TextField(controller: q, decoration: InputDecoration(hintText: tr('Una pregunta para las dos')), onSubmitted: (_) => _go())),
          const SizedBox(width: 10),
          Btn('Comparar', height: 36, busy: busy, onTap: _go),
        ]),
      ),
      if (answers != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(
            builder: (_, c) => Wrap(spacing: 24, runSpacing: 18, children: [
              for (final a in answers!)
                SizedBox(
                  width: c.maxWidth > 560 ? (c.maxWidth - 24) / 2 : c.maxWidth,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${a['provider']}', style: ts(14, w: FontWeight.w600, c: k.act)),
                    const SizedBox(height: 4),
                    SelectableText('${a['text']}', style: ts(14, c: k.fg, h: 1.55)),
                  ]),
                ),
            ]),
          ),
        ),
    ]);
  }
}

// ─────────────── Memoria ───────────────

class _Memory extends StatefulWidget {
  const _Memory(this.s);
  final Session s;
  @override
  State<_Memory> createState() => _MemoryState();
}

class _MemoryState extends State<_Memory> with HostPrefs {
  @override
  Session get session => widget.s;
  List<Map<String, dynamic>>? facts;
  List<Map<String, dynamic>> ideas = [];
  final ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await session.client.call('mem_list');
      facts = [for (final f in r.payload['facts'] as List) Map<String, dynamic>.from(f as Map)];
      ideas = await session.client.ql('mem_suggest_list', 'items');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    if (t.length > 300) return toast(context, 'Como mucho, 300 letras');
    try {
      await session.client.call('mem_add', {'text': t});
      ctl.clear();
      await _load();
    } catch (_) {
      if (mounted) toast(context, 'No se pudo guardar');
    }
  }

  Future<void> _answer(Map<String, dynamic> x, bool ok) async {
    try {
      await session.client.call('mem_suggest_answer', {'id': x['id'], 'accept': ok});
    } catch (_) {}
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = facts;
    if (f == null) return session.online ? const LinearProgressIndicator(minHeight: 2) : _offline(context);
    final k = K.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Section('Lo que Kairo sabe de ti', note: 'Se guarda solo en esta PC. También puedes decirlo hablando: «recuerda que…» u «olvida…».', [
        if (f.isEmpty) const SettingRow('Todavía nada', sub: 'Cuéntale algo que le venga bien saber'),
        for (final x in f)
          SettingRow('${x['text']}',
              trailing: IconB(KI.trash, tip: 'Olvidar', size: 28, iconSize: 18, color: k.mute, onTap: () async {
                try {
                  await session.client.call('mem_delete', {'id': '${x['id']}'});
                  await _load();
                } catch (_) {}
              })),
      ]),
      Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Row(children: [
          Expanded(
            child: Glass(
              radius: 10,
              height: 36,
              child: TextField(
                controller: ctl,
                style: ts(14, c: k.fg),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(hintText: tr('Algo que Kairo deba recordar'), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
                onSubmitted: (_) => _add(),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Btn('Añadir', kind: BtnKind.primary, height: 36, onTap: _add),
        ]),
      ),
      if (ideas.isNotEmpty)
        Section('Kairo propone recordar', [
          for (final x in ideas)
            SettingRow('${x['text']}',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [Btn('No', small: true, onTap: () => _answer(x, false)), const SizedBox(width: 8), Btn('Recordar', small: true, onTap: () => _answer(x, true))])),
        ]),
      if (prefs != null)
        Section('', [
          SettingRow('Proponer recuerdos', sub: 'Como mucho una vez al día. Nunca guarda nada sin tu permiso.', trailing: KSw(value: prefs!['memSuggest'] == true, onChanged: (v) => setPref('memSuggest', v))),
        ]),
    ]);
  }
}

// ─────────────── Seguridad ───────────────

class _Security extends StatefulWidget {
  const _Security(this.s);
  final Session s;
  @override
  State<_Security> createState() => _SecurityState();
}

class _SecurityState extends State<_Security> with HostPrefs {
  @override
  Session get session => widget.s;
  List<Map<String, dynamic>> log = [];

  @override
  Future<void> loadPrefs() async {
    try {
      log = await session.client.ql('sessions', 'sessions');
    } catch (_) {}
    await super.loadPrefs();
  }

  Future<void> _diag() async {
    List<String> l;
    try {
      l = await session.client.diag();
    } catch (_) {
      l = ['La PC no está conectada'];
    }
    if (!mounted) return;
    final k = K.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => KDialog(
        icon: KI.shieldCheck,
        title: const KText('Revisión de Kairo'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: KList([
              for (final x in l)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: KIcon(x.startsWith('OK') ? KI.check : KI.warning, size: 16, color: x.startsWith('OK') ? k.accent : (x.startsWith('AVISO') ? k.amber : k.bad))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tr(x.replaceFirst(RegExp(r'^(OK|AVISO|ERROR|FALLO)\s*[·:—-]?\s*'), '')), style: ts(14, c: k.fg))),
                  ]),
                ),
            ]),
          ),
        ),
        actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
      ),
    );
  }

  Future<void> _errors() async {
    final l = ErrorLog.recent(60);
    await showDialog<void>(
      context: context,
      builder: (ctx) => KDialog(
        icon: KI.terminal,
        title: const KText('Errores de la app'),
        content: SizedBox(width: 560, height: l.isEmpty ? 60 : 360, child: SingleChildScrollView(child: SelectableText(l.isEmpty ? tr('No ha habido ninguno.') : l.join('\n'), style: l.isEmpty ? dim(ctx, 14) : code(ctx, 12)))),
        actions: [
          if (l.isNotEmpty)
            Btn('Vaciar', kind: BtnKind.danger, onTap: () {
              ErrorLog.clear();
              Navigator.pop(ctx);
            }),
          Btn('Cerrar', onTap: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  Future<void> _pair() async {
    final h = session.host!;
    final t = h.newPairToken();
    if (t == null) return toast(context, 'Kairo no está escuchando: reinícialo');
    await showDialog<void>(context: context, builder: (_) => PairDialog(session, t));
    h.pairExpiry.value = null;
  }

  Future<void> _all() => showDialog<void>(
        context: context,
        builder: (ctx) {
          // Por días; las conexiones seguidas del mismo móvil van en una sola fila.
          final days = <String, List<(Map<String, dynamic>, int, int)>>{};
          for (final x in log) {
            final ts = (x['ts'] as int?) ?? 0, l = days.putIfAbsent(_day(ts), () => []);
            final p = l.lastOrNull;
            if (p != null && x['kind'] != 'fail' && p.$1['kind'] == x['kind'] && p.$1['device'] == x['device']) {
              l.last = (p.$1, p.$2 + 1, ts);
            } else {
              l.add((x, 1, ts));
            }
          }
          return KDialog(
            icon: KI.shield,
            title: const KText('Sesiones'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(children: [
                  for (final e in days.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: KList(title: e.key, [for (final (x, n, first) in e.value) _group(ctx, x, n, first)]),
                    ),
                ]),
              ),
            ),
          );
        },
      );

  static String _day(int ts) {
    final t = _when(ts).split(' ').first;
    return t.contains('/') ? 'El $t' : t;
  }

  static String _dev(Object? d) => '$d' == 'Android' ? 'Tu móvil' : '$d';

  Widget _group(BuildContext context, Map<String, dynamic> x, int n, int first) {
    final k = K.of(context), fail = x['kind'] == 'fail';
    final last = nextHour(x['ts'] as int?), from = nextHour(first);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(children: [
        KTile(fail ? KI.warning : x['kind'] == 'pair' ? KI.link : KI.phone, size: 32, iconSize: 18, radius: 9),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(fail ? tr('Intento fallido') : _dev(x['device'])), style: ts(14.5, w: FontWeight.w500, c: fail ? k.bad : k.fg)),
            Text(tr(
                fail
                    ? tr('Alguien no pudo entrar')
                    : x['kind'] == 'pair'
                        ? tr('Se vinculó')
                        : n == 1
                            ? tr('Se conectó')
                            : 'Se conectó $n veces'),
                style: ts(13, c: k.mute)),
          ]),
        ),
        Text(n == 1 || from == last ? last : 'de $from a $last', style: ts(13, c: k.mute)),
      ]),
    );
  }

  Widget _session(BuildContext context, Map<String, dynamic> x) {
    final fail = x['kind'] == 'fail';
    return SettingRow(fail ? 'Intento fallido' : x['kind'] == 'pair' ? 'Se vinculó ${_dev(x['device'])}' : _dev(x['device']),
        color: fail ? K.of(context).bad : null, trailing: _val(context, _when(x['ts'] as int?), 13));
  }

  static String _when(int? ts) {
    if (ts == null) return '';
    final t = hhmmFull(ts);
    return t[0].toUpperCase() + t.substring(1);
  }

  Future<void> _pin(BuildContext context, bool on) async {
    final g = Guard.instance;
    if (on) {
      if (g.hasPin) return g.setLockApp(true);
      return askPin(context);
    }
    if (await confirmDialog(context, 'Quitar el PIN', 'Kairo dejará de pedirlo en esta PC.', ok: 'Quitar', danger: true)) await g.clearPin();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context), h = session.host, p = prefs, g = Guard.instance;
    final wide = MediaQuery.sizeOf(context).width > 700;
    Widget lvl(KIconData i, String t, String d) => Glass(
          radius: 18,
          pad: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KTile(i, size: 30, iconSize: 18, radius: 9),
            const SizedBox(height: 12),
            KText(t, style: ts(15, w: FontWeight.w600, c: k.fg)),
            const SizedBox(height: 3),
            KText(d, style: ts(13, c: k.mute)),
          ]),
        );
    final levels = [
      lvl(KI.check, 'Sin preguntar', 'Volumen, música, abrir programas, notas'),
      lvl(KI.lock, 'Pregunta antes', 'Borrar, mover, instalar, apagar'),
      lvl(KI.block, 'Nunca', 'Contraseñas, formatear, antivirus'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (wide)
        Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, x) in levels.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: x)]]),
          ),
        )
      else
        for (final x in levels) Padding(padding: const EdgeInsets.only(bottom: 12), child: x),
      if (h != null)
        ValueListenableBuilder<Map<String, Object?>>(
          valueListenable: hostHealth,
          builder: (_, hh, __) => ValueListenableBuilder<List<Device>>(
            valueListenable: h.store.devices,
            builder: (context, l, __) {
              final on = {for (final x in ((hh['paired'] as List?) ?? const []).cast<Map>()) if (x['connected'] == true) '${x['name']}'};
              final mine = l.where((d) => !d.revoked && d.name != 'Esta PC').toList();
              return Section('Móviles', [
                for (final d in mine)
                  SettingRow(d.name == 'Android' ? 'Tu móvil' : d.name,
                      sub: '${on.contains(d.name) ? 'Conectado ahora' : d.lastSeen == null ? 'Aún no se ha conectado' : 'Última vez: ${hhmm(d.lastSeen)}'}${d.limited ? ', solo música y volumen' : ''}',
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Sel<bool>(const [(false, 'Puede todo'), (true, 'Solo música y volumen')], d.limited, (v) => h.setLimited(d.id, v)),
                        const SizedBox(width: 8),
                        Btn('Quitar', small: true, onTap: () async {
                          if (await confirmDialog(context, '¿Quitar ${d.name == 'Android' ? 'tu móvil' : d.name}?', 'Dejará de poder usar la PC al momento. Para volver tendrá que vincularse otra vez.', ok: 'Quitar', danger: true)) await h.revoke(d.id);
                        }),
                      ])),
                SettingRow(mine.isEmpty ? 'Vincular tu móvil' : 'Vincular otro', sub: 'Con un código que dura 5 minutos', trailing: Btn('Mostrar código', small: true, onTap: _pair)),
                if (mine.length > 1)
                  SettingRow('¿Has perdido un móvil?', trailing: _redPill(context, 'Quitar todos', () async {
                    if (await confirmDialog(context, '¿Quitar todos los móviles?', 'Ninguno podrá usar la PC hasta que se vincule otra vez.', ok: 'Quitar todos', danger: true)) await h.revokeAll();
                  })),
              ]);
            },
          ),
        ),
      ListenableBuilder(
        listenable: g,
        builder: (context, _) => Section('', [
          if (Platform.isAndroid) ...[
            SettingRow('Huella al abrir Kairo', trailing: KSw(value: g.lockApp, onChanged: g.setLockApp)),
            SettingRow('Huella para dar permiso', sub: 'También para ver la pantalla de la PC', trailing: KSw(value: g.confirmAuth, onChanged: g.setConfirmAuth)),
          ] else ...[
            SettingRow('PIN al abrir Kairo', sub: 'Y tras 15 minutos sin uso', trailing: KSw(value: g.hasPin && g.lockApp, onChanged: (v) => _pin(context, v))),
            if (g.hasPin)
              SettingRow('Tu PIN', trailing: Row(mainAxisSize: MainAxisSize.min, children: [Btn('Cambiar', small: true, onTap: () => askPin(context)), const SizedBox(width: 8), Btn('Bloquear ahora', small: true, onTap: g.lock)])),
          ],
          if (p != null && session.isHost) ...[
            SettingRow('Ver la pantalla y mover el ratón desde el móvil', trailing: KSw(value: p['remoteInput'] == true, onChanged: (v) => setPref('remoteInput', v))),
            SettingRow('Aceptar AnyDesk si lo pides desde el móvil', sub: 'Solo durante 90 segundos, y te pregunta antes', trailing: KSw(value: p['anydesk'] == true, onChanged: (v) => setPref('anydesk', v))),
          ],
        ]),
      ),
      if (session.online)
        Section('Sesiones', [
          if (log.isEmpty) const SettingRow('Sin actividad todavía'),
          for (final x in log.take(3)) _session(context, x),
          if (log.isNotEmpty)
            SettingRow('Ver todas',
                onTap: _all,
                trailing: session.isHost
                    ? Btn('Borrar historial', small: true, onTap: () async {
                        if (!await confirmDialog(context, '¿Borrar el historial?', 'Se borra la lista de conexiones. Ningún móvil se desvincula.', ok: 'Borrar', danger: true)) return;
                        try {
                          await session.client.call('sessions_clear');
                        } catch (_) {
                          if (context.mounted) toast(context, 'No se pudo borrar');
                        }
                        await loadPrefs();
                      })
                    : KIcon(KI.chevronRight, size: 16, color: k.mute)),
        ]),
      Section('', [
        SettingRow('Detener todo', sub: 'Corta lo que Kairo esté haciendo, al momento',
            trailing: _redPill(context, 'Detener', () async {
              try {
                h != null ? await h.panic() : await session.client.call('panic');
              } catch (_) {
                if (context.mounted) toast(context, 'La PC no está conectada');
                return;
              }
              if (context.mounted) toast(context, 'Todo detenido');
            })),
      ]),
      Section('Más', [
        if (h != null)
          SettingRow('Registro de lo que hace Kairo', sub: 'Cada acción, quién la pidió y cómo acabó',
              trailing: Btn('Ver', small: true, onTap: () => showDialog<void>(context: context, builder: (_) => LogPanel(session)))),
        if (h != null)
          SettingRow('Estado de la conexión', sub: 'Tailscale y los móviles de tu red', trailing: Btn('Ver', small: true, onTap: () => showDialog<void>(context: context, builder: (_) => HealthDialog(hostHealth.value)))),
        SettingRow('Revisar que todo funciona', sub: 'Conexión, IAs, copias y errores', trailing: Btn('Revisar', small: true, onTap: _diag)),
        SettingRow('Errores de la app', trailing: Btn('Ver', small: true, onTap: _errors)),
      ]),
    ]);
  }
}

/// Código para vincular un móvil: QR y texto, con los minutos que quedan.
class PairDialog extends StatefulWidget {
  const PairDialog(this.s, this.token, {super.key});
  final Session s;
  final String token;
  @override
  State<PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<PairDialog> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) {
    if (!mounted) return;
    final e = widget.s.host!.pairExpiry.value;
    // Código usado (el móvil ya entró) o caducado: se cierra solo.
    if (e == null || e.isBefore(DateTime.now())) {
      toast(context, e == null ? 'Móvil vinculado' : 'El código ha caducado');
      Navigator.pop(context);
    } else {
      setState(() {});
    }
  });

  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.s.host!.pairExpiry.value;
    final sec = e == null ? 0 : e.difference(DateTime.now()).inSeconds.clamp(0, 600);
    return KDialog(
      icon: KI.phone,
        title: const KText('Vincula tu móvil'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KText('Abre Kairo en el móvil y escanea este código. Los dos tienen que tener Tailscale con la misma cuenta.', style: ts(14.5, c: K.of(context).ink2, h: 1.5)),
          const SizedBox(height: 18),
          Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)), child: QrImageView(data: widget.token, size: 200)),
          const SizedBox(height: 16),
          SelectableText(widget.token, textAlign: TextAlign.center, style: code(context, 13)),
          const SizedBox(height: 6),
          Text(tr('Caduca en ${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}'), style: dim(context, 13)),
        ]),
      ),
      actions: [Btn('Cerrar', onTap: () => Navigator.pop(context))],
    );
  }
}

/// Crear o cambiar el PIN de la PC.
Future<void> askPin(BuildContext context) async {
  final a = TextEditingController(), b = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => KDialog(
      icon: KI.lock,
        title: const KText('Elige un PIN'),
      content: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (c, h) in [(a, 'De 4 a 8 cifras'), (b, 'Repítelo')])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: c,
                autofocus: c == a,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                decoration: InputDecoration(hintText: tr(h)),
                onSubmitted: c == b ? (_) => Navigator.pop(ctx, true) : null,
              ),
            ),
        ]),
      ),
      actions: [Btn('Cancelar', onTap: () => Navigator.pop(ctx, false)), Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true))],
    ),
  );
  if (ok == true) {
    if (a.text != b.text) {
      if (context.mounted) toast(context, 'Los dos PIN no son iguales');
    } else if (!await Guard.instance.setPin(a.text)) {
      if (context.mounted) toast(context, 'El PIN debe tener de 4 a 8 cifras');
    } else {
      await Guard.instance.setLockApp(true);
      if (context.mounted) toast(context, 'PIN guardado');
    }
  }
  Future<void>.delayed(const Duration(seconds: 1), () {
    a.dispose();
    b.dispose();
  });
}

// ─────────────── Privacidad ───────────────

class _Privacy extends StatefulWidget {
  const _Privacy(this.s, this.onIncognito);
  final Session s;
  final VoidCallback? onIncognito;
  @override
  State<_Privacy> createState() => _PrivacyState();
}

class _PrivacyState extends State<_Privacy> with HostPrefs {
  @override
  Session get session => widget.s;

  Future<void> _last(Map<String, dynamic>? c) async {
    var t = '';
    try {
      if (c != null) t = '${(await session.client.q('ai_last', {'chatId': c['id']}))['text']}';
    } catch (_) {}
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => KDialog(
        icon: KI.eye,
        title: const KText('Lo último que se envió'),
        content: SizedBox(width: 620, height: 420, child: SingleChildScrollView(child: SelectableText(t.isEmpty ? tr('Aún no se ha enviado nada.') : t, style: t.isEmpty ? dim(ctx, 14) : code(ctx, 12.5)))),
        actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    if (p == null) return session.online ? const LinearProgressIndicator(minHeight: 2) : _offline(context);
    final k = K.of(context);
    final last = session.all.where((c) => c['incognito'] != true).fold<Map<String, dynamic>?>(null, (a, c) => a == null || ((c['updated'] as num?) ?? 0) > ((a['updated'] as num?) ?? 0) ? c : a);
    final hide = p['redact'] == true;
    InlineSpan tag(String real, String t) {
      // El ejemplo pasa por el mismo filtro que los mensajes de verdad.
      if (!hide || redactSensitive(real) == real) return TextSpan(text: real);
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(gradient: down(k.fill), borderRadius: BorderRadius.circular(6)),
          child: Text(tr(t), style: ts(13, c: k.onFill)),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Section('Lo que sale hacia las IAs', [
        SettingRow('Ocultar datos sensibles', sub: 'Correos, teléfonos y tarjetas se tapan antes de enviar', trailing: KSw(value: hide, onChanged: (v) => setPref('redact', v))),
        SettingRow('Ver lo último que se envió', sub: last == null ? 'Nada todavía' : _SecurityState._when(last['updated'] as int?), trailing: Btn('Ver', small: true, onTap: () => _last(last))),
      ]),
      Glass(
        radius: 18,
        margin: const EdgeInsets.only(bottom: 22),
        pad: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KText('Así lo ve la IA', style: ts(13, c: k.mute)),
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [TextSpan(text: tr('Escribe a ')), tag('ana@correo.com', 'correo'), TextSpan(text: tr(' y dile que llame al ')), tag('612 345 678', 'teléfono')]), style: ts(15, c: k.fg, h: 1.7)),
        ]),
      ),
      Section('Lo que se guarda en esta PC', [
        SettingRow('Borrar conversaciones antiguas', sub: 'Las fijadas se conservan',
            trailing: Sel<int>(const [(0, 'Nunca'), (30, 'A los 30 días'), (90, 'A los 90 días'), (365, 'Al año')], (p['autoDeleteDays'] as num).toInt(), (v) => setPref('autoDeleteDays', v))),
        SettingRow('Historial del portapapeles', sub: 'Las últimas 20 cosas copiadas, sin contraseñas', trailing: KSw(value: p['clipHistory'] != false, onChanged: (v) => setPref('clipHistory', v))),
        if (widget.onIncognito != null) SettingRow('Conversación privada', sub: 'No se guarda ni se recuerda', trailing: Btn('Abrir una', small: true, onTap: widget.onIncognito)),
      ]),
    ]);
  }
}

// ─────────────── Control de pantalla ───────────────

class _Screen extends StatefulWidget {
  const _Screen(this.s);
  final Session s;
  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> with HostPrefs {
  @override
  Session get session => widget.s;

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    Widget line(double w, double top, int c) => Padding(padding: EdgeInsets.only(top: top), child: Container(width: w, height: 8, decoration: BoxDecoration(color: Color(c), borderRadius: BorderRadius.circular(4))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Glass(
        radius: 18,
        margin: const EdgeInsets.only(bottom: 22),
        pad: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 210,
              width: double.infinity,
              child: Stack(children: [
                const Positioned.fill(child: ColoredBox(color: Color(0xFF1D2740))),
                Positioned(right: 60, top: -70, child: Container(width: 220, height: 220, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE4EAF6)))),
                const Positioned(left: 0, right: 0, bottom: 0, height: 58, child: ColoredBox(color: Color(0xFF0A0F1B))),
                Positioned(
                  left: 150,
                  top: 34,
                  child: Container(
                    width: 400,
                    height: 150,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
                    decoration: BoxDecoration(color: const Color(0xFFEEF2F9), borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x590A141C), blurRadius: 34, offset: Offset(0, 12))]),
                    child: Stack(children: [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [line(150, 0, 0xFFCDD6DC), line(230, 11, 0xFFDFE5E9)]),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: const Color(0xFFE3E9ED), borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0xCC6E96FF), blurRadius: 18), BoxShadow(color: Color(0xFF8FB2FF), spreadRadius: 3)]),
                          child: KText('Guardar', style: ts(13, w: FontWeight.w500, c: const Color(0xFF17212B))),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          KText('Kairo lee los botones de la ventana que tienes delante y usa solo los que hacen falta.', style: ts(13, c: k.mute)),
        ]),
      ),
      ValueListenableBuilder<bool>(
        valueListenable: act.Actions.screenEnabled,
        builder: (_, on, __) => Section('', [
          SettingRow('Permitir que lea y use ventanas', sub: 'Solo cuando se lo pides', trailing: KSw(value: on, onChanged: (v) => session.host!.setScreen(v))),
          if (prefs != null)
            SettingRow('Hacer captura si no le basta', sub: 'Solo de esa ventana, nunca del escritorio entero', trailing: KSw(value: prefs!['screenShot'] != false, onChanged: (v) => setPref('screenShot', v))),
        ]),
      ),
      Section('Nunca toca', const [SettingRow('Campos de contraseña'), SettingRow('Avisos de administrador'), SettingRow('La pantalla de bloqueo')]),
    ]);
  }
}

// ─────────────── Encender la PC (móvil) ───────────────

/// «Encender la PC al llegar a casa»: se marca la red WiFi actual como casa.
class _ArriveRow extends StatefulWidget {
  const _ArriveRow(this.c);
  final ClientConn c;
  @override
  State<_ArriveRow> createState() => _ArriveRowState();
}

class _ArriveRowState extends State<_ArriveRow> {
  bool on = false;
  String? home;

  @override
  void initState() {
    super.initState();
    () async {
      final a = ArriveHome.instance;
      final e = await a.enabled, h = await a.home;
      if (mounted) {
        setState(() {
          on = e;
          home = h;
        });
      }
    }();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingRow('Encender la PC al llegar a casa',
            sub: home == null ? 'Primero marca tu wifi de casa' : 'Al volver a tu wifi, como mucho cada 6 horas',
            trailing: KSw(
              value: on && home != null,
              onChanged: home == null
                  ? null
                  : (v) async {
                      await ArriveHome.instance.setEnabled(v);
                      setState(() => on = v);
                    },
            )),
        Divider(color: K.of(context).line),
        SettingRow('Este wifi es mi casa', sub: home == null ? 'Conéctate al wifi de casa y márcalo' : 'Marcado',
            trailing: Btn('Marcar', small: true, onTap: () async {
              final n = await ArriveHome.wifiSubnet();
              if (n == null) {
                if (context.mounted) toast(context, 'No estás conectado a un wifi');
                return;
              }
              await ArriveHome.instance.setHome(n);
              setState(() => home = n);
              if (context.mounted) toast(context, 'Casa guardada');
            })),
      ]);
}

class _Power extends StatefulWidget {
  const _Power(this.s);
  final Session s;
  @override
  State<_Power> createState() => _PowerState();
}

class _PowerState extends State<_Power> {
  String? bridge;

  @override
  void initState() {
    super.initState();
    BridgeClient.savedCode().then((v) => mounted ? setState(() => bridge = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.s.client;
    final b = bridge == null ? null : decodeBridgeCode(bridge!);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Section('En casa', note: 'Funciona en el mismo wifi que la PC. Fuera de casa hace falta el puente.', [
        SettingRow('Encender ahora',
            trailing: Btn('Encender', small: true, onTap: () async {
              await c.wake();
              if (context.mounted) toast(context, c.wakeStatus.value);
            })),
        ValueListenableBuilder<String>(
          valueListenable: c.macInfo,
          builder: (_, m, __) => SettingRow('Tarjeta de red de la PC', sub: m.isEmpty ? 'Conéctate una vez con la PC encendida' : 'Guardada', trailing: Btn('Actualizar', small: true, onTap: c.refreshMac)),
        ),
        _ArriveRow(c),
        ValueListenableBuilder<List<String>>(
          valueListenable: c.queue,
          builder: (_, q, __) => SettingRow('Tareas para cuando se encienda', sub: q.isEmpty ? 'Ninguna' : q.join(', '), trailing: q.isEmpty ? null : Btn('Vaciar', small: true, onTap: c.queueClear)),
        ),
      ]),
      Section('Fuera de casa', note: 'Una TV box Android con Kairo en «modo puente» recibe tu orden y enciende la PC desde dentro de tu red.', [
        SettingRow(b == null ? 'Sin puente' : 'Puente listo',
            sub: b == null ? 'Escanea el código que enseña la TV box' : b.host,
            trailing: b == null
                ? Btn('Escanear', small: true, onTap: () async {
                    final v = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScanPage(prefix: 'krb-')));
                    if (v == null) return;
                    final ok = await BridgeClient.save(v);
                    if (!context.mounted) return;
                    toast(context, ok ? 'Puente guardado' : 'Ese código no es de un puente');
                    if (ok) setState(() => bridge = v.trim().toLowerCase());
                  })
                : _redPill(context, 'Quitar', () async {
                    await BridgeClient.clear();
                    setState(() => bridge = null);
                  })),
        if (b != null)
          SettingRow('Probar el puente',
              trailing: Btn('Probar', small: true, onTap: () async {
                final mac = c.macInfo.value;
                if (mac.isEmpty) return toast(context, 'Falta la tarjeta de red de la PC');
                final e = await BridgeClient.wake(mac);
                if (context.mounted) toast(context, e ?? 'El puente ha enviado la orden');
              })),
      ]),
    ]);
  }
}

class _Notif extends StatelessWidget {
  const _Notif();
  @override
  Widget build(BuildContext context) {
    final n = Notifier.instance;
    return Section('', note: 'Una notificación fija mantiene la conexión para avisarte aunque Kairo esté cerrado.', [
      ValueListenableBuilder<bool>(valueListenable: n.enabled, builder: (_, on, __) => SettingRow('Avisarme con la app cerrada', trailing: KSw(value: on, onChanged: n.setEnabled))),
      ValueListenableBuilder<String>(valueListenable: n.status, builder: (_, st, __) => SettingRow('Estado', sub: st.isEmpty ? 'Sin datos todavía' : st)),
    ]);
  }
}

// ─────────────── Copias y datos ───────────────

class _Data extends StatefulWidget {
  const _Data(this.s);
  final Session s;
  @override
  State<_Data> createState() => _DataState();
}

class _DataState extends State<_Data> with HostPrefs {
  @override
  Session get session => widget.s;

  /// «Última copia: 2026-12-10 08:50 (…)» → (título, línea).
  (String, String) _say(String v) {
    final m = RegExp(r'(\d{4})-(\d\d)-(\d\d) (\d\d):(\d\d)').firstMatch(v);
    if (m == null) return v.contains('falló') ? ('La copia no se pudo hacer', v) : (v.startsWith('Haciendo') ? 'Guardando una copia' : 'Aún no hay copias', 'Se hace sola una vez al día');
    final d = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!));
    final n = DateTime.now(), days = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    final when = days == 0 ? 'hoy' : days == 1 ? 'ayer' : 'el ${d.day}/${d.month}';
    return (days <= 2 ? 'Todo está a salvo' : 'Hace días que no hay copia', 'Última copia $when a las ${m[4]}:${m[5]}');
  }

  @override
  Widget build(BuildContext context) {
    final h = session.host, k = K.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (h != null) ...[
        ValueListenableBuilder<String>(
          valueListenable: h.backup.info,
          builder: (_, v, __) {
            final (t, d) = _say(v);
            return _Hero(KI.check, t, d, 'Copiar ahora', (_) => h.backup.runNow(), size: 18);
          },
        ),
        Section('', [
          if (prefs != null) SettingRow('Copia automática', sub: 'Una al día', trailing: KSw(value: prefs!['autoBackup'] != false, onChanged: (v) => setPref('autoBackup', v))),
          SettingRow('Volver a una copia anterior',
              trailing: Btn('Elegir', small: true, onTap: () async {
                final names = await Recovery.backups();
                if (!context.mounted) return;
                String nice(String n) {
                  final m = RegExp(r'(\d{4})(\d\d)(\d\d)').firstMatch(n);
                  return '${m == null ? n : '${m[3]}/${m[2]}/${m[1]}'}${n.startsWith('pre_') ? ', antes de restaurar' : ''}';
                }

                final pick = await showDialog<String>(
                  context: context,
                  builder: (ctx) => KDialog(
                    icon: KI.restore,
        title: const KText('¿A qué día quieres volver?'),
                    content: SizedBox(
                      width: 340,
                      child: SingleChildScrollView(
                        child: KList([
                          if (names.isEmpty) const SettingRow('No hay copias todavía'),
                          for (final n in names) SettingRow(nice(n), onTap: () => Navigator.pop(ctx, n), trailing: KIcon(KI.chevronRight, size: 16, color: k.mute)),
                        ]),
                      ),
                    ),
                    actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
                  ),
                );
                if (pick == null || !context.mounted) return;
                if (await confirmDialog(context, '¿Volver a la copia del ${nice(pick)}?', 'Al cerrar y abrir Kairo se cambiarán los datos de ahora por los de ese día. Antes se guarda una copia de los de ahora.', ok: 'Volver a esa copia')) {
                  await Recovery.requestRestore(pick);
                  if (context.mounted) toast(context, 'Listo: cierra Kairo y ábrelo otra vez');
                }
              })),
          SettingRow('Copia con contraseña',
              sub: 'Para un USB o para la nube',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Btn('Abrir una', small: true, onTap: () => importSecureBackup(context)),
                const SizedBox(width: 8),
                Btn('Crear', small: true, onTap: () => exportSecureBackup(context)),
              ])),
        ]),
      ],
      Section('Tus datos', [
        SettingRow('Exportar las conversaciones', sub: 'Se guardan en Documentos',
            trailing: Btn('Exportar', small: true, onTap: () async {
              try {
                final r = await session.client.call('chat_export');
                if (context.mounted) toast(context, 'Guardado en ${r.payload['path']}');
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo exportar');
              }
            })),
        SettingRow('Informe para revisar problemas', sub: 'Sin claves ni datos personales',
            trailing: Btn('Guardar', small: true, onTap: () async {
              final path = await exportDiagnostics(session);
              if (context.mounted) toast(context, path == null ? 'No se pudo guardar' : 'Guardado en $path');
            })),
      ]),
      if (h != null)
        Section('', [
          SettingRow('Empezar de cero', sub: 'Borra conversaciones, memoria, reglas y ajustes. Antes guarda una copia.',
              trailing: _redPill(context, 'Restablecer', () async {
                if (!await confirmDialog(context, '¿Empezar de cero?', 'Se guarda una copia en Documentos y se borran los datos de Kairo en esta PC. Las claves de las IAs y los móviles se conservan. Kairo se cerrará.', ok: 'Continuar', danger: true)) return;
                if (!context.mounted || !await confirmDialog(context, '¿Seguro?', 'Es la última pregunta.', ok: 'Sí, empezar de cero', danger: true)) return;
                final out = await factoryReset();
                if (context.mounted) toast(context, out);
                if (out.startsWith('Copia')) {
                  await Future<void>.delayed(const Duration(seconds: 2));
                  await KTray.instance.quit();
                }
              })),
        ])
      else
        Section('Este móvil', [
          SettingRow('Desvincular de la PC', sub: 'Tendrás que escanear un código nuevo para volver',
              trailing: _redPill(context, 'Desvincular', () async {
                if (await confirmDialog(context, '¿Desvincular este móvil?', 'Dejará de estar conectado a tu PC.', ok: 'Desvincular', danger: true)) {
                  await session.client.forget();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              })),
        ]),
    ]);
  }
}

// ─────────────── Acerca de ───────────────

class _About extends StatefulWidget {
  const _About(this.s, this.onGuide);
  final Session s;
  final VoidCallback? onGuide;
  @override
  State<_About> createState() => _AboutState();
}

const _news = [
  'Diseño nuevo: tu día en una línea, con lo que ya pasó arriba y lo que viene abajo.',
  'Al hablar, la línea baja y la conversación ocupa su sitio, con permisos claros.',
  'Un solo buscador (Ctrl K) para modos, conversaciones y ajustes.',
  'Reglas escritas como frases, que se cambian tocando una palabra.',
  'Bloqueo con PIN en una ventana pequeña que crece al entrar.',
  'Más IAs gratis: NVIDIA, Cohere, Z.ai, Cloudflare y Pollinations.',
  'El guardián: enciende Kairo o apaga la PC desde el móvil aunque Kairo esté cerrado.',
  'Kairo también para Linux y macOS, en versión preliminar.',
];

class _AboutState extends State<_About> {
  bool busy = false;
  String out = '';

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 30),
        child: Column(children: [
          const Glass(radius: 26, width: 104, height: 104, child: Center(child: KLogo(86))),
          const SizedBox(height: 18),
          Text(tr('Kairo'), style: ts(26, w: FontWeight.w600, c: k.fg, ls: -.78)),
          Text('${tr('Versión')} $kVersion', style: ts(14, c: k.mute)),
          const SizedBox(height: 16),
          Btn('Buscar actualizaciones', busy: busy, onTap: () async {
            setState(() => busy = true);
            final r = await findUpdate(context, widget.s);
            if (mounted) {
              setState(() {
                busy = false;
                out = r;
              });
            }
          }),
          if (out.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(out, textAlign: TextAlign.center, style: ts(13, c: k.mute))),
        ]),
      ),
      Section('', [
        SettingRow('Hecho por', trailing: _val(context, '.lucxifvr_')),
        SettingRow('Novedades de esta versión',
            trailing: Btn('Leer', small: true, onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => KDialog(
                    title: Text(tr('Kairo $kVersion')),
                    content: SizedBox(
                      width: 460,
                      child: SingleChildScrollView(child: KList([for (final n in _news) SettingRow(n)])),
                    ),
                    actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
                  ),
                ))),
        if (widget.onGuide != null) SettingRow('Guía del primer día', trailing: Btn('Abrir', small: true, onTap: widget.onGuide)),
      ], note: 'Letras: Inter y JetBrains Mono, con licencia abierta SIL.'),
    ]);
  }
}

/// Icono del lanzador de Android.
class _AltIcon extends StatefulWidget {
  const _AltIcon();
  @override
  State<_AltIcon> createState() => _AltIconState();
}

class _AltIconState extends State<_AltIcon> {
  static const _ch = MethodChannel('kairo/icon');
  String cur = 'IconCrimson';
  @override
  void initState() {
    super.initState();
    _ch.invokeMethod<String>('get').then((v) => mounted && v != null ? setState(() => cur = v) : null).catchError((Object _) => null);
  }

  @override
  Widget build(BuildContext context) => Section('Icono de la app', note: 'El inicio del móvil puede tardar unos segundos en cambiarlo.', [
        SettingRow('Estilo',
            trailing: Seg<String>(const [('IconCrimson', 'Ónix'), ('IconLight', 'Platino'), ('IconMono', 'Línea')], cur, (v) async {
              try {
                await _ch.invokeMethod('set', {'name': v});
                setState(() => cur = v);
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo cambiar el icono');
              }
            })),
      ]);
}
