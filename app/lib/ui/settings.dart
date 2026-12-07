import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../actions/actions.dart' as act;
import '../ai/chain.dart';
import '../ai/types.dart';
import '../error_log.dart';
import '../net/bridge.dart';
import '../net/pairing.dart';
import '../net/recovery.dart';
import '../notify.dart';
import '../prefs.dart';
import 'app.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'settings_extra.dart';
import 'mobile.dart' show ScanPage;

class _Sec {
  const _Sec(this.title, this.sub, this.icon, this.build);
  final String title, sub;
  final KIconData icon;
  final Widget Function(Session) build;
}

List<_Sec> _sections(Session s) => [
      _Sec('General', 'Tema, tamaño de texto y contraste', KI.palette, (s) => const _General()),
      _Sec('Personalización', 'Tono, instrucciones propias y ciudad', KI.pencil, (s) => PersonalSection(s)),
      _Sec('IAs y límites', 'Cadena de IAs gratuitas y presupuesto', KI.sparkle, (s) => _Ais(s)),
      _Sec('Memoria', 'Lo que Kairo recuerda de ti', KI.memory, (s) => _Memory(s)),
      _Sec('Tareas programadas', 'Órdenes que se ejecutan solas', KI.calendar, (s) => _Schedule(s)),
      _Sec('Seguridad', 'Dispositivos, niveles y diagnóstico', KI.shield, (s) => _Security(s)),
      _Sec('Privacidad', 'Datos sensibles, incógnito y borrado automático', KI.eye, (s) => PrivacySection(s)),
      if (s.isHost) _Sec('Control de pantalla', 'Lectura y control de ventanas', KI.desktop, (s) => _Screen(s)),
      if (!s.isHost) _Sec('Encendido de la PC', 'Wake-on-LAN y puente en casa', KI.power, (s) => _Power(s)),
      if (!s.isHost) _Sec('Notificaciones', 'Avisos y conexión en segundo plano', KI.bell, (s) => const _Notif()),
      _Sec('Datos', 'Exportar, copias y restauración', KI.folder, (s) => _Data(s)),
      _Sec('Acerca de', 'Versión y licencias', KI.info, (s) => const _About()),
    ];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.s, {super.key, this.initial = 0, this.onBack, this.onSection});
  final Session s;
  final int initial;
  final VoidCallback? onBack;
  final ValueChanged<int>? onSection;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late int sec = widget.initial;

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final secs = _sections(widget.s);
    if (sec >= secs.length) sec = 0;
    if (!widget.s.isHost) {
      return Scaffold(
        appBar: AppBar(backgroundColor: k.bg, surfaceTintColor: Colors.transparent, title: KText('Ajustes', style: display(context, 20))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Panel(
            pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < secs.length; i++) ...[
                if (i > 0) const Divider(),
                SettingRow(secs[i].title, sub: secs[i].sub, icon: secs[i].icon, trailing: KIcon(KI.chevronRight, color: k.mute), onTap: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(backgroundColor: k.bg, surfaceTintColor: Colors.transparent, title: Text(tr(secs[i].title), style: display(context, 20))),
                      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [secs[i].build(widget.s)]),
                    ),
                  ));
                }),
              ],
            ]),
          ),
        ]),
      );
    }
    return Row(children: [
      Container(
        width: 268,
        decoration: BoxDecoration(color: k.s1, border: Border(right: BorderSide(color: k.line))),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconB(KI.arrowBack, tip: 'Volver al chat', onTap: widget.onBack),
            const SizedBox(width: 6),
            KText('Ajustes', style: display(context, 19)),
          ]),
          const SizedBox(height: 16),
          for (var i = 0; i < secs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Material(
                color: sec == i ? k.s2 : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() => sec = i);
                    widget.onSection?.call(i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    child: Row(children: [
                      KIcon(secs[i].icon, size: 17, color: sec == i ? k.accent : k.dim),
                      const SizedBox(width: 11),
                      Text(tr(secs[i].title), style: body(context, 13.5, w: sec == i ? FontWeight.w600 : FontWeight.w500, col: sec == i ? k.fg : k.dim)),
                    ]),
                  ),
                ),
              ),
            ),
          const Spacer(),
          Text(copyright, style: mono(context, 8.5, col: k.mute)),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(40, 32, 40, 40), children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                KText('// ajustes', style: mono(context, 12, col: k.accent)),
                const SizedBox(height: 6),
                Text(tr(secs[sec].title), style: display(context, 30)),
                const SizedBox(height: 4),
                Text(tr(secs[sec].sub), style: dim(context, 14)),
                const SizedBox(height: 24),
                KeyedSubtree(key: ValueKey(sec), child: secs[sec].build(widget.s)),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

Widget _offline(BuildContext c) => Section('Sin conexión', [
      SettingRow('Disponible con la PC conectada', sub: 'Este ajuste se guarda en la PC.', icon: KI.cloudOff),
    ]);

class _Seg<T> extends StatelessWidget {
  const _Seg(this.items, this.value, this.on);
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> on;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final i in items)
          GestureDetector(
            onTap: () => on(i.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(color: value == i.$1 ? k.s2 : Colors.transparent, borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: value == i.$1 ? k.line2 : Colors.transparent)),
              child: Text(i.$2, style: ts(12, w: FontWeight.w600, c: value == i.$1 ? k.fg : k.mute)),
            ),
          ),
      ]),
    );
  }
}

// ─────────────── General ───────────────

class _General extends StatelessWidget {
  const _General();
  @override
  Widget build(BuildContext context) {
    final p = Prefs.instance;
    return ListenableBuilder(
      listenable: p,
      builder: (_, __) => Column(children: [
        Section('Apariencia', [
          SettingRow('Tema', sub: 'Oscuro como tu web, claro o según el sistema',
              trailing: _Seg([(ThemeMode.dark, 'Oscuro'), (ThemeMode.light, 'Claro'), (ThemeMode.system, 'Auto')], p.mode, p.setMode)),
          SettingRow('Tamaño del texto',
              trailing: _Seg([(0.9, 'S'), (1.0, 'M'), (1.15, 'L'), (1.3, 'XL')], p.textScale, p.setScale)),
          SettingRow('Alto contraste', sub: 'Textos secundarios y bordes más marcados',
              trailing: Switch(value: p.contrast, onChanged: p.setContrast)),
          SettingRow('Color de acento', sub: K.palettes[p.palette.clamp(0, K.palettes.length - 1)].$1,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < K.palettes.length; i++)
                  Tooltip(
                    message: K.palettes[i].$1,
                    child: GestureDetector(
                      onTap: () => p.setPalette(i),
                      child: Container(
                        width: 22,
                        height: 22,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          color: K.palettes[i].$2,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.palette == i ? K.of(context).fg : Colors.transparent, width: 2),
                        ),
                      ),
                    ),
                  ),
              ])),
          SettingRow('Densidad', sub: 'Compacta muestra más contenido en pantalla',
              trailing: _Seg([(false, 'Cómoda'), (true, 'Compacta')], p.dense, p.setDense)),
          SettingRow('Idioma / Language', trailing: _Seg([('es', 'Español'), ('en', 'English')], p.lang, p.setLang)),
        ]),
        Section('Sensaciones', [
          SettingRow('Sonidos sutiles', sub: Platform.isAndroid ? 'Vibración suave al enviar, terminar o pedir confirmación' : 'Tonos suaves al enviar, terminar o pedir confirmación',
              trailing: Switch(value: p.sounds, onChanged: p.setSounds)),
          SettingRow('Reducir animaciones', sub: 'Para accesibilidad o equipos lentos', trailing: Switch(value: p.reduceMotion, onChanged: p.setReduceMotion)),
        ]),
        if (Platform.isAndroid) const _AltIcon(),
      ]),
    );
  }
}

// ─────────────── IAs ───────────────

class _Ais extends StatelessWidget {
  const _Ais(this.s);
  final Session s;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.isHost)
          ProvidersPanel(s.host!.chain)
        else
          Section('Cadena de IAs', [
            const SettingRow('Se configura en la PC',
                sub: 'Las claves se guardan cifradas en la PC y se copian al móvil para responder preguntas con la PC apagada.',
                icon: KI.desktop),
          ]),
        _Budget(s),
        if (s.online) AiPrefsSection(s),
        if (s.online) SpotifySection(s),
      ]);
}

class ProvidersPanel extends StatefulWidget {
  const ProvidersPanel(this.chain, {super.key});
  final AiChain chain;
  @override
  State<ProvidersPanel> createState() => _ProvidersPanelState();
}

class _ProvidersPanelState extends State<ProvidersPanel> {
  final ctl = <String, TextEditingController>{};
  final models = <String, List<String>>{};
  final sel = <String, String?>{};
  final msg = <String, String>{};
  final busy = <String>{};
  String? open;
  AiChain get ch => widget.chain;

  static const _links = {
    'gemini': 'aistudio.google.com/apikey',
    'groq': 'console.groq.com/keys',
    'mistral': 'console.mistral.ai/api-keys',
    'openrouter': 'openrouter.ai/keys (modelos «:free»)',
    'ollama': 'ollama.com · se ejecuta en esta PC, sin clave',
  };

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
      if (mounted) setState(() => msg[id] = 'Error: ${e.runtimeType}');
    }
    if (mounted) setState(() => busy.remove(id));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<ProviderCfg>>(
        valueListenable: ch.cfgs,
        builder: (_, l, __) => ValueListenableBuilder<Map<String, ProviderState>>(
          valueListenable: ch.states,
          builder: (_, st, __) => Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: KText('// CADENA DE IAS · SE USAN EN ESTE ORDEN', style: label(context))),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  Btn('Comprobar todas', icon: KI.broadcast, small: true, busy: busy.contains('*'), onTap: () => _do('*', () async {
                        final r = await ch.checkAll();
                        return '${r.values.where((x) => x == 'Disponible' || x == 'Solo texto').length} de ${r.length} responden.';
                      })),
                  Btn('Prueba completa con acciones', icon: KI.checklist, small: true, kind: BtnKind.ghost, busy: busy.contains('**'),
                      onTap: () => _do('**', () async {
                            final r = await ch.checkAll(full: true);
                            return '${r.values.where((x) => x == 'Disponible').length} de ${r.length} admiten acciones.';
                          })),
                  if ((msg['*'] ?? msg['**'] ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(msg['**'] ?? msg['*']!, style: dim(context, 12.5))),
                ]),
              ),
              for (var i = 0; i < l.length; i++) _tile(context, i, l[i], st[l[i].id], l.length),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: KText('Todas son gratuitas sin tarjeta. Si una falla o llega a su límite, Kairo pasa a la siguiente sin perder la tarea. '
                    'Los consumos los cuenta Kairo; los límites reales los fija cada proveedor y pueden cambiar.', style: dim(context, 12)),
              ),
            ]),
          ),
        ),
      );

  Widget _tile(BuildContext context, int i, ProviderCfg c, ProviderState? s, int n) {
    final k = K.of(context);
    final status = s?.status ?? 'Sin configurar';
    final col = !c.enabled
        ? k.mute
        : switch (status) {
            'Disponible' => k.green,
            'Solo texto' || 'Comprobando…' || 'Sin comprobar' || 'En espera (límite alcanzado)' || 'Sin respuesta' => k.amber,
            'Sin configurar' => k.mute,
            _ => k.accent,
          };
    final expanded = open == c.id;
    final list = models[c.id] ?? const <String>[];
    return Panel(
      margin: const EdgeInsets.only(bottom: 8),
      pad: EdgeInsets.zero,
      border: expanded ? k.line2 : null,
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => open = expanded ? null : c.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(children: [
              KText('${i + 1}'.padLeft(2, '0'), style: mono(context, 12, col: k.mute)),
              const SizedBox(width: 12),
              Dot(col),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: body(context, 14, w: FontWeight.w600)),
                  KText('${c.enabled ? status : 'Desactivada'}${s?.tools == true ? ' · acciones ✓' : ''} · hoy ${s?.today ?? 0} · mes ${s?.month ?? 0}'
                      '${s?.checked == null ? '' : ' · comprobada ${hhmm(s!.checked!.millisecondsSinceEpoch)}'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(context, 10.5, col: col == k.mute ? k.mute : col)),
                  if (c.enabled && (s?.note ?? '').isNotEmpty && !expanded)
                    Text(s!.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: dim(context, 11.5)),
                ]),
              ),
              IconB(KI.chevronUp, tip: 'Subir', size: 28, onTap: i == 0 ? null : () => ch.move(c.id, -1)),
              IconB(KI.chevronDown, tip: 'Bajar', size: 28, onTap: i == n - 1 ? null : () => ch.move(c.id, 1)),
              Switch(value: c.enabled, onChanged: (v) => ch.setEnabled(c.id, v)),
            ]),
          ),
        ),
        if (expanded)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: k.line))),
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KText('Obtener clave: ${_links[c.id] ?? ''}', style: mono(context, 11, col: k.dim)),
              if ((s?.note ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(s!.note, style: body(context, 12.5, col: col == k.mute ? k.dim : col))),
              const SizedBox(height: 10),
              if (c.needsKey)
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _c(c.id),
                      obscureText: true,
                      style: mono(context, 12.5, col: k.fg),
                      decoration: InputDecoration(hintText: tr('Pega aquí la clave de API (se guarda cifrada)')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Btn('Guardar', kind: BtnKind.primary, onTap: () => _do(c.id, () async {
                        final key = _c(c.id).text.trim();
                        if (key.isEmpty || key.length > 300) return 'Clave vacía o no válida';
                        await ch.setKey(c.id, key);
                        _c(c.id).clear();
                        final r = await ch.autoPick(c.id, (t) {
                          if (mounted) setState(() => msg[c.id] = t);
                        });
                        sel[c.id] = await ch.getModel(c.id);
                        return 'Clave guardada. $r';
                      })),
                ]),
              if (c.needsAccount) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: TextField(controller: _c('${c.id}_acct'), decoration: InputDecoration(hintText: tr('ID de cuenta')))),
                  const SizedBox(width: 8),
                  Btn('Guardar', onTap: () => _do(c.id, () async {
                        await ch.setAccount(c.id, _c('${c.id}_acct').text.trim());
                        return 'ID de cuenta guardado';
                      })),
                ]),
              ],
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Btn('Elegir el mejor modelo', icon: KI.wand, small: true, busy: busy.contains(c.id),
                    onTap: () => _do(c.id, () async {
                          final r = await ch.autoPick(c.id, (t) {
                            if (mounted) setState(() => msg[c.id] = t);
                          });
                          sel[c.id] = await ch.getModel(c.id);
                          return r;
                        })),
                Btn('Probar ahora', icon: KI.play, small: true, busy: busy.contains('${c.id}!'), onTap: () => _do('${c.id}!', () async {
                      final st = await ch.check(c.id, full: true);
                      return 'Resultado: $st';
                    })),
                Btn('Ver modelos', small: true, kind: BtnKind.ghost, onTap: () => _do(c.id, () async {
                      final l = await ch.listModels(c.id);
                      models[c.id] = l;
                      return '${l.length} modelos disponibles';
                    })),
                if (list.isNotEmpty)
                  DropdownButton<String>(
                    value: list.contains(sel[c.id]) ? sel[c.id] : null,
                    hint: KText('Modelo', style: dim(context, 12.5)),
                    underline: const SizedBox.shrink(),
                    dropdownColor: k.s2,
                    style: mono(context, 12, col: k.fg),
                    items: [for (final m in list) DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) async {
                      setState(() => sel[c.id] = v);
                      if (v != null) await ch.setModel(c.id, v);
                    },
                  )
                else
                  Text(sel[c.id] ?? 'sin modelo', style: mono(context, 11.5, col: k.dim)),
              ]),
              if ((msg[c.id] ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(msg[c.id]!, style: body(context, 12.5, col: k.dim))),
            ]),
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
      ctl.text = '${b['limit'] ?? 0}';
      block = b['block'] == true;
      info = '${b['info'] ?? ''}';
      loaded = true;
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return widget.s.online ? const SizedBox.shrink() : _offline(context);
    return Section('Presupuesto diario de tokens', note: info, [
      SettingRow('Límite diario', sub: '0 = sin límite. Avisa al 80 % y al 100 %.',
          trailing: SizedBox(width: 130, child: TextField(controller: ctl, keyboardType: TextInputType.number, textAlign: TextAlign.right, style: mono(context, 13)))),
      SettingRow('Pausar las IAs al llegar al límite', trailing: Switch(value: block, onChanged: (v) => setState(() => block = v))),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Align(
          alignment: Alignment.centerRight,
          child: Btn('Guardar', kind: BtnKind.primary, small: true, onTap: () async {
            final n = int.tryParse(ctl.text.trim());
            if (n == null || n < 0 || n > 100000000) return toast(context, 'Escribe un número válido');
            try {
              await widget.s.client.budgetSet(n, block);
              await _load();
              if (context.mounted) toast(context, 'Presupuesto guardado');
            } catch (_) {
              if (context.mounted) toast(context, 'No se pudo guardar');
            }
          }),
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

class _MemoryState extends State<_Memory> {
  List<Map<String, dynamic>>? facts;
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
      final r = await widget.s.client.call('mem_list');
      facts = [for (final f in r.payload['facts'] as List) Map<String, dynamic>.from(f as Map)];
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    if (t.length > 300) return toast(context, 'Máximo 300 caracteres');
    try {
      await widget.s.client.call('mem_add', {'text': t});
      ctl.clear();
      await _load();
    } catch (_) {
      if (mounted) toast(context, 'No se pudo guardar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = facts;
    if (f == null) return widget.s.online ? const LinearProgressIndicator(minHeight: 2) : _offline(context);
    final k = K.of(context);
    return Column(children: [
      MemSuggestions(widget.s),
      Section('Añadir recuerdo', note: 'También puedes escribir en cualquier chat «recuerda que …» u «olvida …». Máx. 50 recuerdos.', [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Expanded(child: TextField(controller: ctl, maxLength: 300, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                decoration: InputDecoration(hintText: tr('Ej.: mi carpeta de trabajo es Documentos\\Proyectos')), onSubmitted: (_) => _add())),
            const SizedBox(width: 8),
            Btn('Añadir', kind: BtnKind.primary, onTap: _add),
          ]),
        ),
      ]),
      Section('Recuerdos (${f.length})', [
        if (f.isEmpty) const Empty(KI.memory, 'Sin recuerdos guardados'),
        for (final x in f)
          SettingRow('${x['text']}', sub: hhmm(x['ts'] as int?), trailing: IconB(KI.trash, tip: 'Olvidar', color: k.accent, onTap: () async {
            try {
              await widget.s.client.call('mem_delete', {'id': '${x['id']}'});
              await _load();
            } catch (_) {}
          })),
      ]),
    ]);
  }
}

// ─────────────── Tareas programadas ───────────────

class _Schedule extends StatefulWidget {
  const _Schedule(this.s);
  final Session s;
  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  List<Map<String, dynamic>>? tasks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      tasks = await widget.s.client.schedList();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  String _rep(Object? r) => switch (r) { 'daily' => 'Cada día', 'weekdays' => 'Lun–Vie', _ => 'Una vez' };

  Future<void> _add() async {
    final text = TextEditingController();
    var time = const TimeOfDay(hour: 9, minute: 0);
    var rep = 'daily';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const KText('Nueva tarea programada'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: text, maxLines: 3, maxLength: 500, decoration: InputDecoration(hintText: tr('Qué debe hacer Kairo (ej.: dime el espacio libre del disco)'))),
              const SizedBox(height: 10),
              Row(children: [
                Btn('${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}', icon: KI.clock, onTap: () async {
                  final t = await showTimePicker(context: ctx, initialTime: time);
                  if (t != null) set(() => time = t);
                }),
                const SizedBox(width: 10),
                _Seg([('daily', 'Diaria'), ('weekdays', 'Lun–Vie'), ('once', 'Una vez')], rep, (v) => set(() => rep = v)),
              ]),
              const SizedBox(height: 10),
              KText('Respeta los mismos permisos: lo delicado pedirá confirmación.', style: dim(ctx, 12)),
            ]),
          ),
          actions: [
            Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx, false)),
            Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (ok == true && text.text.trim().isNotEmpty) {
      try {
        await widget.s.client.schedAdd(text.text.trim(), '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}', rep);
        await _load();
      } catch (_) {
        if (mounted) toast(context, 'No se pudo guardar (máx. 30 tareas)');
      }
    }
    text.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = tasks;
    if (t == null) return widget.s.online ? const LinearProgressIndicator(minHeight: 2) : _offline(context);
    final k = K.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerLeft, child: Btn('Nueva tarea', icon: KI.add, kind: BtnKind.primary, onTap: _add)),
      const SizedBox(height: 16),
      Section('Tareas (${t.length})', note: 'Se ejecutan en la PC si está encendida y Kairo abierto (margen de 15 min).', [
        if (t.isEmpty) const Empty(KI.calendar, 'Sin tareas programadas'),
        for (final x in t)
          SettingRow('${x['text']}',
              sub: '${x['time']} · ${_rep(x['repeat'])}${'${x['last'] ?? ''}'.isEmpty ? '' : ' · última: ${x['last']}'}',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(value: x['enabled'] == true, onChanged: (v) async {
                  await widget.s.client.schedToggle('${x['id']}', v);
                  await _load();
                }),
                IconB(KI.trash, tip: 'Borrar', color: k.accent, onTap: () async {
                  await widget.s.client.schedDel('${x['id']}');
                  await _load();
                }),
              ])),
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

class _SecurityState extends State<_Security> {
  String? token;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _diag() async {
    List<String> l;
    try {
      l = await widget.s.client.diag();
    } catch (_) {
      l = ['La PC no está conectada'];
    }
    if (!mounted) return;
    final k = K.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const KText('Autodiagnóstico'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final x in l)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(x, style: mono(ctx, 11.5, col: x.startsWith('OK') ? k.green : (x.startsWith('AVISO') ? k.amber : k.accent))),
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
      builder: (ctx) => AlertDialog(
        title: const KText('Registro de errores'),
        content: SizedBox(width: 560, height: 360, child: SingleChildScrollView(child: SelectableText(l.isEmpty ? 'Sin errores registrados.' : l.join('\n'), style: mono(ctx, 11)))),
        actions: [
          Btn('Vaciar', kind: BtnKind.danger, onTap: () {
            ErrorLog.clear();
            Navigator.pop(ctx);
          }),
          Btn('Cerrar', onTap: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final k = K.of(context);
    final h = s.host;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const GuardSection(),
      if (h != null) ...[
        Section('Vincular un móvil', note: 'El código sirve una sola vez y caduca en 5 minutos. Viaja solo por Tailscale (red privada cifrada).', [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: token == null
                ? Row(children: [
                    Expanded(child: KText('Genera un código y escanéalo con Kairo en el móvil.', style: dim(context, 13))),
                    Btn('Nuevo código', icon: KI.qr, kind: BtnKind.primary, onTap: () {
                      final t = h.newPairToken();
                      if (t == null) return toast(context, 'El anfitrión no está escuchando');
                      setState(() => token = t);
                      _t?.cancel();
                      _t = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
                    }),
                  ])
                : ValueListenableBuilder<DateTime?>(
                    valueListenable: h.pairExpiry,
                    builder: (_, e, __) {
                      if (e == null || e.isBefore(DateTime.now())) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _t?.cancel();
                          if (mounted && token != null) setState(() => token = null);
                        });
                        return KText('Código usado o caducado', style: dim(context, 13));
                      }
                      final sec = e.difference(DateTime.now()).inSeconds;
                      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.all(10),
                          child: QrImageView(data: token!, size: 170),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            KText('Caduca en ${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}', style: display(context, 20)),
                            const SizedBox(height: 8),
                            KText('Código manual', style: label(context)),
                            const SizedBox(height: 4),
                            SelectableText(token!, style: mono(context, 12.5, col: k.fg)),
                            const SizedBox(height: 12),
                            Btn('Anular', kind: BtnKind.ghost, small: true, onTap: () {
                              h.pairExpiry.value = null;
                              setState(() => token = null);
                            }),
                          ]),
                        ),
                      ]);
                    },
                  ),
          ),
        ]),
        ValueListenableBuilder<List<Device>>(
          valueListenable: h.store.devices,
          builder: (_, l, __) {
            final act = l.where((d) => !d.revoked && d.name != 'Esta PC').toList();
            return Section('Dispositivos vinculados (${act.length})', [
              if (act.isEmpty) const Empty(KI.phone, 'Ningún móvil vinculado'),
              for (final d in act)
                SettingRow(d.name, icon: KI.phone, sub: d.lastSeen == null ? 'Nunca conectado' : 'Última conexión: ${hhmm(d.lastSeen)}',
                    trailing: Btn('Revocar', kind: BtnKind.danger, small: true, onTap: () async {
                      if (await confirmDialog(context, 'Revocar ${d.name}', 'Perderá el acceso de inmediato y tendrá que vincularse de nuevo.', ok: 'Revocar', danger: true)) {
                        await h.revoke(d.id);
                      }
                    })),
              if (act.isNotEmpty)
                SettingRow('Revocar todos', sub: 'Úsalo si pierdes el móvil', icon: KI.phoneOff,
                    trailing: Btn('Revocar todos', kind: BtnKind.danger, small: true, onTap: () async {
                      if (await confirmDialog(context, 'Revocar todos', 'Todos los móviles perderán el acceso.', ok: 'Revocar todos', danger: true)) {
                        await h.revokeAll();
                      }
                    })),
            ]);
          },
        ),
      ],
      Section('Niveles de acción', note: 'Kairo decide los permisos con reglas fijas; la IA nunca puede cambiarlos.', [
        SettingRow('Libres', sub: 'Volumen, multimedia, abrir programas/carpetas/webs, consultar sistema, leer y crear en Documentos, Descargas y Escritorio.',
            trailing: Dot(k.green)),
        SettingRow('Con confirmación', sub: 'Modificar, mover o borrar (a la Papelera), portapapeles, bloquear, apagar/reiniciar/suspender.',
            trailing: Dot(k.amber)),
        SettingRow('Bloqueadas', sub: 'Todo lo que no está en el catálogo: formatear, registro, antivirus, contraseñas, ejecutar descargas…',
            trailing: Dot(k.accent)),
      ]),
      Section('Herramientas', [
        SettingRow('Detener todo ahora', sub: 'Apaga el control de pantalla y cancela lo que esté en curso', icon: KI.halt,
            trailing: Btn('Detener', kind: BtnKind.danger, small: true, onTap: () async {
              if (h != null) {
                await h.panic();
              } else {
                try {
                  await s.client.call('panic');
                } catch (_) {
                  if (context.mounted) toast(context, 'La PC no está conectada');
                  return;
                }
              }
              if (context.mounted) toast(context, 'Todo detenido');
            })),
        SettingRow('Autodiagnóstico', sub: 'Revisa conexión, IAs, copias y errores', icon: KI.shieldCheck,
            trailing: KIcon(KI.chevronRight, color: k.mute), onTap: _diag),
        SettingRow('Registro de errores', sub: 'Errores internos de esta app', icon: KI.terminal,
            trailing: KIcon(KI.chevronRight, color: k.mute), onTap: _errors),
      ]),
      if (s.online) SessionsSection(s),
    ]);
  }
}

// ─────────────── Pantalla ───────────────

class _Screen extends StatelessWidget {
  const _Screen(this.s);
  final Session s;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: act.Actions.screenEnabled,
        builder: (_, on, __) => Column(children: [
          Section('Control de pantalla', [
            SettingRow('Permitir que Kairo lea y use ventanas', sub: on ? 'ACTIVO: la IA puede leer la ventana activa, hacer clic y escribir.' : 'Desactivado',
                trailing: Switch(value: on, onChanged: (v) => s.host!.setScreen(v))),
          ]),
          Section('Cómo funciona', [
            const SettingRow('1 · Sin pantalla primero', sub: 'Si basta una herramienta directa (volumen, archivos…), no se mira la pantalla.', icon: KI.bolt),
            const SettingRow('2 · Lectura de controles', sub: 'UI Automation: lista numerada de botones y campos de la ventana activa, sin imagen.', icon: KI.tree),
            const SettingRow('3 · Captura solo si hace falta', sub: 'Solo de la ventana activa, con zoom bajo demanda. Nunca el escritorio completo.', icon: KI.frame),
            const SettingRow('Límites', sub: 'No escribe en campos de contraseña, no toca UAC ni la pantalla de bloqueo, y corta bucles repetidos.', icon: KI.block),
          ]),
        ]),
      );
}

// ─────────────── Encendido (móvil) ───────────────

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
    return Column(children: [
      Section('Wake-on-LAN', note: 'Funciona en el mismo WiFi que la PC. Fuera de casa necesitas el puente.', [
        ValueListenableBuilder<String>(
          valueListenable: c.macInfo,
          builder: (_, m, __) => SettingRow('Tarjeta de red de la PC', sub: m.isEmpty ? 'Desconocida: conéctate una vez con la PC encendida' : 'Guardada ✓',
              icon: KI.cable,
              trailing: IconB(KI.refresh, tip: 'Actualizar', onTap: c.refreshMac)),
        ),
        SettingRow('Encender ahora', icon: KI.power,
            trailing: Btn('Encender', kind: BtnKind.primary, small: true, onTap: () async {
              await c.wake();
              if (context.mounted) toast(context, c.wakeStatus.value);
            })),
        ValueListenableBuilder<List<String>>(
          valueListenable: c.queue,
          builder: (_, q, __) => SettingRow('Cola de tareas', sub: q.isEmpty ? 'Vacía' : q.join(' · '), icon: KI.queue,
              trailing: q.isEmpty ? null : Btn('Vaciar', small: true, kind: BtnKind.ghost, onTap: c.queueClear)),
        ),
      ]),
      Section('Puente en casa (TV box)', note: 'Una TV box Android con Kairo en «modo puente» y Tailscale recibe la orden firmada y enciende la PC dentro de tu red.', [
        SettingRow(b == null ? 'Sin puente configurado' : 'Puente: ${b.host}',
            sub: b == null ? 'Escanea el código que muestra la TV box' : 'Las órdenes van firmadas y caducan en 90 s',
            icon: KI.router,
            trailing: b == null
                ? Btn('Escanear', icon: KI.scan, small: true, kind: BtnKind.primary, onTap: () async {
                    final v = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScanPage(prefix: 'krb-')));
                    if (v == null) return;
                    final ok = await BridgeClient.save(v);
                    if (!context.mounted) return;
                    toast(context, ok ? 'Puente guardado' : 'Código de puente no válido');
                    if (ok) setState(() => bridge = v.trim().toLowerCase());
                  })
                : Btn('Quitar', small: true, kind: BtnKind.danger, onTap: () async {
                    await BridgeClient.clear();
                    setState(() => bridge = null);
                  })),
        if (b != null)
          SettingRow('Probar el puente', sub: 'Envía la orden de encendido a través de la TV box', icon: KI.play,
              trailing: Btn('Probar', small: true, onTap: () async {
                final mac = c.macInfo.value;
                if (mac.isEmpty) return toast(context, 'Falta la MAC de la PC');
                final e = await BridgeClient.wake(mac);
                if (context.mounted) toast(context, e ?? 'El puente envió el paquete de encendido');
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
    return Section('Notificaciones', note: 'Sin servicios de pago: la notificación fija mantiene la conexión para avisarte de confirmaciones y respuestas.', [
      ValueListenableBuilder<bool>(
        valueListenable: n.enabled,
        builder: (_, on, __) => SettingRow('Conexión en segundo plano', sub: 'Muestra una notificación fija mientras está activa',
            trailing: Switch(value: on, onChanged: n.setEnabled)),
      ),
      ValueListenableBuilder<String>(
        valueListenable: n.status,
        builder: (_, st, __) => SettingRow('Estado', sub: st.isEmpty ? '—' : st, icon: KI.info),
      ),
    ]);
  }
}

// ─────────────── Datos ───────────────

class _Data extends StatelessWidget {
  const _Data(this.s);
  final Session s;
  @override
  Widget build(BuildContext context) {
    final h = s.host;
    final k = K.of(context);
    return Column(children: [
      Section('Chats', [
        SettingRow('Exportar todos los chats', sub: 'Archivo JSON en Documentos\\Kairo de la PC', icon: KI.download,
            trailing: Btn('Exportar', small: true, onTap: () async {
              try {
                final r = await s.client.call('chat_export');
                if (context.mounted) toast(context, 'Exportado: ${r.payload['path']}');
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo exportar (¿PC conectada?)');
              }
            })),
      ]),
      if (h != null)
        Section('Copias de seguridad', note: 'Copia automática diaria (se guardan las últimas). La restauración se aplica al reiniciar Kairo.', [
          ValueListenableBuilder<String>(
            valueListenable: h.backup.info,
            builder: (_, v, __) => SettingRow('Copia ahora', sub: v, icon: KI.cloudUp, trailing: Btn('Copiar', small: true, onTap: h.backup.runNow)),
          ),
          SettingRow('Restaurar una copia…', icon: KI.restore, trailing: KIcon(KI.chevronRight, color: k.mute), onTap: () async {
            final names = await Recovery.backups();
            if (!context.mounted) return;
            final pick = await showDialog<String>(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: const KText('Restaurar copia'),
                children: [
                  if (names.isEmpty) Padding(padding: const EdgeInsets.all(20), child: KText('No hay copias todavía.', style: dim(ctx, 13))),
                  for (final n in names) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, n), child: Text(n, style: mono(ctx, 12.5, col: k.fg))),
                ],
              ),
            );
            if (pick == null || !context.mounted) return;
            if (await confirmDialog(context, 'Restaurar $pick', 'Al cerrar y abrir Kairo se reemplazarán los datos actuales (antes se guarda una copia de seguridad).')) {
              await Recovery.requestRestore(pick);
              if (context.mounted) toast(context, 'Restauración programada: reinicia Kairo');
            }
          }),
        ]),
      if (h != null) const SecureBackupSection(),
      MaintenanceSection(s),
      if (h == null)
        Section('Este móvil', [
          SettingRow('Olvidar el vínculo', sub: 'Borra las credenciales de este móvil. Tendrás que vincularlo de nuevo.', icon: KI.link,
              trailing: Btn('Olvidar', kind: BtnKind.danger, small: true, onTap: () async {
                if (await confirmDialog(context, 'Olvidar vínculo', 'Este móvil dejará de estar conectado a tu PC.', ok: 'Olvidar', danger: true)) {
                  await s.client.forget();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              })),
        ]),
    ]);
  }
}

class _About extends StatelessWidget {
  const _About();
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Panel(
      pad: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const KLogo(48, tile: true),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [const TextSpan(text: 'kairo'), TextSpan(text: '_', style: TextStyle(color: k.accent))]), style: display(context, 24)),
            KText('v$kVersion · Windows + Android', style: mono(context, 11.5)),
          ]),
        ]),
        const SizedBox(height: 16),
        KText('Asistente que controla tu PC con lenguaje natural usando solo IAs y servicios gratuitos. '
            'Tus datos se quedan en tu PC; la conexión viaja por Tailscale.', style: dim(context, 13.5)),
        const SizedBox(height: 14),
        KText('Fuentes: Space Grotesk, Plus Jakarta Sans y JetBrains Mono (SIL Open Font License).', style: dim(context, 12)),
        const SizedBox(height: 16),
        const Signature(size: 12),
        const SizedBox(height: 8),
        Text(copyright, style: mono(context, 10, col: k.mute)),
      ]),
    );
  }
}


/// Icono alternativo del lanzador de Android (Carmesí, Claro o Monocromo).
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
  Widget build(BuildContext context) => Section('Icono de la app', note: 'El lanzador puede tardar unos segundos en actualizarse.', [
        SettingRow('Estilo del icono',
            trailing: _Seg([('IconCrimson', 'Carmesí'), ('IconLight', 'Claro'), ('IconMono', 'Mono')], cur, (v) async {
              try {
                await _ch.invokeMethod('set', {'name': v});
                setState(() => cur = v);
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo cambiar el icono');
              }
            })),
      ]);
}
