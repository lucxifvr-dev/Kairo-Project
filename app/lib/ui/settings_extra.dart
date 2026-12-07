import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../net/secure_backup.dart';
import 'package:share_plus/share_plus.dart';
import '../error_log.dart';
import 'app.dart';
import 'guard.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Lee y guarda los ajustes del anfitrión (viven en la PC; el móvil los cambia por la conexión).
mixin HostPrefs<T extends StatefulWidget> on State<T> {
  Session get session;
  Map<String, dynamic>? prefs;

  @override
  void initState() {
    super.initState();
    loadPrefs();
  }

  Future<void> loadPrefs() async {
    try {
      prefs = await session.client.q('settings_get');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> setPref(String k, Object v) async {
    final old = prefs?[k];
    setState(() => prefs = {...?prefs, k: v});
    try {
      await session.client.call('settings_set', {'key': k, 'value': v});
    } catch (e) {
      setState(() => prefs = {...?prefs, k: old});
      if (mounted) toast(context, '$e'.contains('local_only') ? 'Este permiso solo se cambia desde la propia PC' : 'No se pudo guardar');
    }
  }

  Widget offline() => Section('Sin conexión', [const SettingRow('Disponible con la PC conectada', icon: KI.cloudOff)]);
}

class Seg<V> extends StatelessWidget {
  const Seg(this.items, this.value, this.on, {super.key});
  final List<(V, String)> items;
  final V value;
  final ValueChanged<V> on;
  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.line)),
      child: Wrap(children: [
        for (final i in items)
          GestureDetector(
            onTap: () => on(i.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                  color: value == i.$1 ? k.s2 : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: value == i.$1 ? k.line2 : Colors.transparent)),
              child: Text(i.$2, style: ts(12, w: FontWeight.w600, c: value == i.$1 ? k.fg : k.mute)),
            ),
          ),
      ]),
    );
  }
}

// ─────────────── Personalización ───────────────

class PersonalSection extends StatefulWidget {
  const PersonalSection(this.s, {super.key});
  final Session s;
  @override
  State<PersonalSection> createState() => _PersonalSectionState();
}

class _PersonalSectionState extends State<PersonalSection> with HostPrefs {
  @override
  Session get session => widget.s;
  final custom = TextEditingController(), city = TextEditingController();
  bool filled = false;

  @override
  void dispose() {
    custom.dispose();
    city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    if (p == null) return widget.s.online ? const LinearProgressIndicator(minHeight: 2) : offline();
    if (!filled) {
      custom.text = '${p['custom'] ?? ''}';
      city.text = '${p['city'] ?? ''}';
      filled = true;
    }
    return Column(children: [
      Section('Tono de las respuestas', [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Seg([('breve', 'Breve'), ('amable', 'Amable'), ('hacker', 'Terminal'), ('profesor', 'Profesor'), ('ensename', 'Enséñame')],
              '${p['tone']}', (v) => setPref('tone', v)),
        ),
        SettingRow('Modo enséñame', sub: 'Con «Enséñame», Kairo no ejecuta nada: te guía paso a paso para que lo hagas tú.', icon: KI.info),
      ]),
      Section('Instrucciones propias', note: 'Se añaden a cada conversación. Máx. 2000 caracteres.', [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            TextField(controller: custom, minLines: 3, maxLines: 6, maxLength: 2000, decoration: InputDecoration(hintText: tr('Ej.: llámame Alex, prefiero respuestas con listas, mi carpeta de proyectos es Documentos\\Proyectos'))),
            const SizedBox(height: 8),
            Btn('Guardar', kind: BtnKind.primary, small: true, onTap: () async {
              await setPref('custom', custom.text.trim());
              if (context.mounted) toast(context, 'Instrucciones guardadas');
            }),
          ]),
        ),
      ]),
      Section('Tu ciudad', note: 'Para el clima del resumen de la mañana (Open-Meteo, gratis y sin cuenta).', [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(child: TextField(controller: city, maxLength: 80, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null, decoration: InputDecoration(hintText: tr('Ciudad')))),
            const SizedBox(width: 8),
            Btn('Guardar', kind: BtnKind.primary, small: true, onTap: () async {
              await setPref('city', city.text.trim());
              if (context.mounted) toast(context, 'Ciudad guardada');
            }),
          ]),
        ),
        SettingRow('Resumen de la mañana', sub: 'Al arrancar la PC por primera vez cada día: hora, clima, sistema, notas y tareas del día.',
            trailing: Switch(value: p['morning'] == true, onChanged: (v) => setPref('morning', v))),
      ]),
    ]);
  }
}

// ─────────────── Privacidad ───────────────

class PrivacySection extends StatefulWidget {
  const PrivacySection(this.s, {super.key});
  final Session s;
  @override
  State<PrivacySection> createState() => _PrivacySectionState();
}

class _PrivacySectionState extends State<PrivacySection> with HostPrefs {
  @override
  Session get session => widget.s;
  @override
  Widget build(BuildContext context) {
    final p = prefs;
    if (p == null) return widget.s.online ? const LinearProgressIndicator(minHeight: 2) : offline();
    return Column(children: [
      Section('Datos que salen hacia las IAs', [
        SettingRow('Ocultar datos sensibles', sub: 'Correos, teléfonos, tarjetas e IBAN se sustituyen antes de enviar el texto a una IA externa.',
            trailing: Switch(value: p['redact'] == true, onChanged: (v) => setPref('redact', v))),
        SettingRow('Ver qué se envió', sub: 'En cada chat: menú ⋯ › «Ver qué se envió a la IA».', icon: KI.eye),
      ]),
      Section('Chats', [
        SettingRow('Modo incógnito', sub: 'Botón de incógnito junto a «Chat nuevo»: no se guarda en disco, no crea recuerdos y desaparece al cerrar Kairo.', icon: KI.incognito),
        SettingRow('Borrado automático', sub: 'Borra los chats sin actividad (los fijados se conservan).',
            trailing: Seg([(0, 'Nunca'), (30, '30 días'), (90, '90 días'), (365, '1 año')], (p['autoDeleteDays'] as num).toInt(), (v) => setPref('autoDeleteDays', v))),
      ]),
    ]);
  }
}

// ─────────────── IA: preferencias, comparar y sugerencias ───────────────

class AiPrefsSection extends StatefulWidget {
  const AiPrefsSection(this.s, {super.key});
  final Session s;
  @override
  State<AiPrefsSection> createState() => _AiPrefsSectionState();
}

class _AiPrefsSectionState extends State<AiPrefsSection> with HostPrefs {
  @override
  Session get session => widget.s;
  final q = TextEditingController();
  List<Map<String, dynamic>>? answers;
  bool busy = false;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    if (p == null) return const SizedBox.shrink();
    final k = K.of(context);
    return Column(children: [
      Section('Automatismos', [
        SettingRow('Elegir IA según la tarea', sub: 'Preguntas simples → la más rápida; control de pantalla → la que ve imágenes.',
            trailing: Switch(value: p['smartRoute'] == true, onChanged: (v) => setPref('smartRoute', v))),
        SettingRow('Abrir Ollama si las demás fallan', sub: 'Si todas las IAs en la nube fallan, Kairo arranca Ollama (IA local) y lo reintenta.',
            trailing: Switch(value: p['ollamaAuto'] == true, onChanged: (v) => setPref('ollamaAuto', v))),
        SettingRow('Memoria que propone', sub: 'Tras conversaciones largas, sugiere un dato para recordar. Nunca guarda nada sin tu permiso.',
            trailing: Switch(value: p['memSuggest'] == true, onChanged: (v) => setPref('memSuggest', v))),
      ]),
      Section('Comparar respuestas', note: 'La misma pregunta a las dos primeras IAs disponibles, sin acciones.', [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(child: TextField(controller: q, decoration: InputDecoration(hintText: tr('Escribe una pregunta…')))),
            const SizedBox(width: 8),
            Btn('Comparar', icon: KI.compare, kind: BtnKind.primary, small: true, busy: busy, onTap: () async {
              if (q.text.trim().isEmpty) return;
              setState(() => busy = true);
              try {
                answers = [for (final a in (await session.client.call('ai_compare', {'text': q.text.trim()})).payload['answers'] as List) Map<String, dynamic>.from(a as Map)];
              } catch (e) {
                if (context.mounted) toast(context, '$e'.contains('need_two') ? 'Hacen falta dos IAs disponibles' : 'No se pudo comparar');
              }
              if (mounted) setState(() => busy = false);
            }),
          ]),
        ),
        if (answers != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LayoutBuilder(
              builder: (_, c) => Wrap(spacing: 10, runSpacing: 10, children: [
                for (final a in answers!)
                  Container(
                    width: c.maxWidth > 600 ? (c.maxWidth - 10) / 2 : c.maxWidth,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: k.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      KText('${a['provider']}', style: mono(context, 11, col: k.accent)),
                      const SizedBox(height: 6),
                      SelectableText('${a['text']}', style: body(context, 13, h: 1.5)),
                    ]),
                  ),
              ]),
            ),
          ),
      ]),
    ]);
  }
}

class MemSuggestions extends StatefulWidget {
  const MemSuggestions(this.s, {super.key});
  final Session s;
  @override
  State<MemSuggestions> createState() => _MemSuggestionsState();
}

class _MemSuggestionsState extends State<MemSuggestions> {
  List<Map<String, dynamic>> items = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      items = await widget.s.client.ql('mem_suggest_list', 'items');
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final k = K.of(context);
    return Section('Sugerencias de Kairo', note: 'Kairo cree que podría serte útil recordar esto. Tú decides.', [
      for (final x in items)
        SettingRow('${x['text']}', icon: KI.lightbulb, trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconB(KI.close, tip: 'Descartar', color: k.dim, onTap: () => _answer(x, false)),
          IconB(KI.check, tip: 'Recordar', color: k.green, onTap: () => _answer(x, true)),
        ])),
    ]);
  }

  Future<void> _answer(Map<String, dynamic> x, bool ok) async {
    try {
      await widget.s.client.call('mem_suggest_answer', {'id': x['id'], 'accept': ok});
    } catch (_) {}
    await _load();
  }
}

// ─────────────── Seguridad: sesiones y permisos remotos ───────────────

class SessionsSection extends StatefulWidget {
  const SessionsSection(this.s, {super.key});
  final Session s;
  @override
  State<SessionsSection> createState() => _SessionsSectionState();
}

class _SessionsSectionState extends State<SessionsSection> with HostPrefs {
  @override
  Session get session => widget.s;
  List<Map<String, dynamic>> items = [];

  @override
  Future<void> loadPrefs() async {
    try {
      items = await session.client.ql('sessions', 'sessions');
    } catch (_) {}
    await super.loadPrefs();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final p = prefs;
    return Column(children: [
      if (p != null && widget.s.isHost)
        Section('Control remoto avanzado', note: 'Solo se cambian desde esta PC. Siempre puedes cortarlo con «Detener todo».', [
          SettingRow('Ver la pantalla y usar ratón/teclado desde el móvil',
              sub: 'El móvil pedirá tu huella o PIN para abrirlo. En la PC aparece un aviso mientras se usa.',
              trailing: Switch(value: p['remoteInput'] == true, onChanged: (v) => setPref('remoteInput', v))),
          SettingRow('Aceptar AnyDesk pedido desde el móvil',
              sub: 'Kairo abre AnyDesk y acepta la conexión entrante solo durante 90 s después de que la pidas (con confirmación).',
              trailing: Switch(value: p['anydesk'] == true, onChanged: (v) => setPref('anydesk', v))),
        ]),
      Section('Historial de sesiones', note: 'Conexiones de móviles e intentos fallidos. 3 fallos en 10 min generan un aviso.', [
        if (items.isEmpty) const Empty(KI.lock, 'Sin actividad registrada'),
        for (final x in items.take(30))
          SettingRow(
            switch (x['kind']) { 'fail' => 'Intento fallido', 'pair' => 'Móvil vinculado: ${x['device']}', _ => 'Conexión: ${x['device']}' },
            sub: '${hhmm(x['ts'] as int?)}${'${x['code'] ?? ''}'.isEmpty ? '' : ' · ${x['code']}'}',
            trailing: Dot(x['kind'] == 'fail' ? k.accent : k.green, size: 6),
          ),
      ]),
    ]);
  }
}

// ─────────────── Bloqueo: PIN (PC) / huella (móvil) ───────────────

class GuardSection extends StatelessWidget {
  const GuardSection({super.key});
  @override
  Widget build(BuildContext context) {
    final g = Guard.instance;
    return ListenableBuilder(
      listenable: g,
      builder: (_, __) => Platform.isAndroid
          ? Section('Bloqueo con huella', note: 'Usa la huella o el PIN de tu teléfono. Nada se guarda fuera del móvil.', [
              SettingRow('Pedir huella al abrir Kairo', trailing: Switch(value: g.lockApp, onChanged: g.setLockApp)),
              SettingRow('Huella para aprobar acciones', sub: 'También para ver la pantalla de la PC y traer su portapapeles.',
                  trailing: Switch(value: g.confirmAuth, onChanged: g.setConfirmAuth)),
            ])
          : Section('PIN de Kairo en esta PC', note: 'Protege la app si alguien más usa tu PC. El PIN se guarda cifrado (hash con sal).', [
              SettingRow(g.hasPin ? 'PIN configurado' : 'Sin PIN', icon: KI.lock,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Btn(g.hasPin ? 'Cambiar' : 'Crear PIN', small: true, kind: BtnKind.primary, onTap: () => _setPin(context)),
                    if (g.hasPin) ...[
                      const SizedBox(width: 6),
                      Btn('Quitar', small: true, kind: BtnKind.danger, onTap: () async {
                        if (await confirmDialog(context, 'Quitar PIN', 'Kairo dejará de pedir PIN en esta PC.', ok: 'Quitar', danger: true)) await g.clearPin();
                      }),
                    ],
                  ])),
              if (g.hasPin) ...[
                SettingRow('Bloquear al abrir y tras 15 min sin uso', trailing: Switch(value: g.lockApp, onChanged: g.setLockApp)),
                SettingRow('Bloquear ahora', icon: KI.lock, trailing: Btn('Bloquear', small: true, onTap: g.lock)),
              ],
            ]),
    );
  }

  Future<void> _setPin(BuildContext context) async {
    final a = TextEditingController(), b = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const KText('PIN de Kairo'),
        content: SizedBox(
          width: 320,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, obscureText: true, keyboardType: TextInputType.number, maxLength: 8, decoration: InputDecoration(labelText: tr('PIN (4 a 8 cifras)'))),
            const SizedBox(height: 8),
            TextField(controller: b, obscureText: true, keyboardType: TextInputType.number, maxLength: 8, decoration: InputDecoration(labelText: tr('Repite el PIN'))),
          ]),
        ),
        actions: [
          Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx, false)),
          Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok == true) {
      if (a.text != b.text) {
        if (context.mounted) toast(context, 'Los PIN no coinciden');
      } else if (!await Guard.instance.setPin(a.text)) {
        if (context.mounted) toast(context, 'El PIN debe tener de 4 a 8 cifras');
      } else {
        await Guard.instance.setLockApp(true);
        if (context.mounted) toast(context, 'PIN guardado');
      }
    }
    a.dispose();
    b.dispose();
  }
}

// ─────────────── Spotify ───────────────

class SpotifySection extends StatefulWidget {
  const SpotifySection(this.s, {super.key});
  final Session s;
  @override
  State<SpotifySection> createState() => _SpotifySectionState();
}

class _SpotifySectionState extends State<SpotifySection> {
  Map<String, dynamic>? st;
  final ctl = TextEditingController();
  bool busy = false;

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
      st = await widget.s.client.q('spotify_status');
      if (ctl.text.isEmpty) ctl.text = '${st?['client'] ?? ''}';
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = st;
    if (p == null) return const SizedBox.shrink();
    final on = p['connected'] == true;
    return Section('Spotify', note: 'Gratis. Con cuenta Free la API no puede reproducir: Kairo busca con la API y abre la canción en tu app de Spotify.', [
      SettingRow(on ? 'Conectado ✓' : 'No conectado', icon: KI.music,
          trailing: on ? Btn('Desconectar', small: true, kind: BtnKind.danger, onTap: () async {
                  await widget.s.client.call('spotify_disconnect');
                  await _load();
                }) : null),
      if (!on && widget.s.isHost)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KText('1. Entra en developer.spotify.com/dashboard y crea una app (gratis).\n'
                '2. En «Redirect URIs» añade exactamente: ${p['redirect']}\n'
                '3. Marca «Web API», guarda y copia el Client ID aquí.', style: dim(context, 12.5)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: ctl, decoration: InputDecoration(hintText: tr('Client ID (32 caracteres)')))),
              const SizedBox(width: 8),
              Btn('Conectar', kind: BtnKind.primary, small: true, busy: busy, onTap: () async {
                setState(() => busy = true);
                try {
                  final r = await widget.s.client.q('spotify_connect', {'client': ctl.text.trim()});
                  if (context.mounted) toast(context, '${r['text']}');
                } catch (_) {
                  if (context.mounted) toast(context, 'No se pudo conectar');
                }
                busy = false;
                await _load();
              }),
            ]),
          ]),
        ),
      if (!on && !widget.s.isHost) const SettingRow('Se conecta desde la PC', sub: 'La autorización se abre en el navegador de la PC.', icon: KI.desktop),
    ]);
  }
}

// ─────────────── Mantenimiento: actualizaciones y diagnóstico ───────────────

const kVersion = '1.1.0';

/// Compara versiones «1.2.3». Devuelve true si [a] es más nueva que [b].
bool newerVersion(String a, String b) {
  List<int> p(String v) => [for (final x in v.replaceFirst(RegExp('^v'), '').split('.')) int.tryParse(x.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0];
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final m = i < x.length ? x[i] : 0, n = i < y.length ? y[i] : 0;
    if (m != n) return m > n;
  }
  return false;
}

class MaintenanceSection extends StatefulWidget {
  const MaintenanceSection(this.s, {super.key});
  final Session s;
  @override
  State<MaintenanceSection> createState() => _MaintenanceSectionState();
}

class _MaintenanceSectionState extends State<MaintenanceSection> {
  String upd = '';
  bool busy = false;

  Future<void> _check() async {
    setState(() {
      busy = true;
      upd = 'Comprobando…';
    });
    upd = await checkUpdate(widget.s);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Section('Mantenimiento', [
        SettingRow('Buscar actualizaciones', sub: upd.isEmpty ? 'Versión instalada: $kVersion' : upd, icon: KI.update,
            trailing: Btn('Buscar', small: true, busy: busy, onTap: _check)),
        SettingRow('Exportar diagnóstico', sub: 'Informe sin claves ni tokens, para revisar problemas.', icon: KI.terminal,
            trailing: Btn('Exportar', small: true, onTap: () async {
              final path = await exportDiagnostics(widget.s);
              if (!context.mounted) return;
              toast(context, path == null ? 'No se pudo exportar' : 'Guardado: $path');
            })),
      ]);
}

/// Consulta la última versión publicada en GitHub Releases (gratis, sin cuenta).
Future<String> checkUpdate(Session s) async {
  var url = 'https://api.github.com/repos/lucxifvr-dev/kairo/releases/latest';
  try {
    url = '${(await s.client.q('settings_get'))['updateUrl'] ?? url}';
  } catch (_) {}
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final rq = await c.getUrl(Uri.parse(url));
    rq.headers.set('User-Agent', 'kairo-app');
    final r = await rq.close().timeout(const Duration(seconds: 10));
    final body = await utf8.decodeStream(r);
    if (r.statusCode == 404) return 'Aún no hay versiones publicadas en GitHub';
    if (r.statusCode != 200) return 'No se pudo comprobar (${r.statusCode})';
    final j = jsonDecode(body) as Map;
    final tag = '${j['tag_name'] ?? ''}';
    if (tag.isEmpty || !newerVersion(tag, kVersion)) return 'Tienes la última versión ($kVersion)';
    final page = '${j['html_url'] ?? ''}';
    if (Platform.isWindows && page.startsWith('https://github.com/')) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', page]);
    }
    return 'Nueva versión $tag disponible${Platform.isWindows ? ' (abierta en el navegador)' : ': $page'}';
  } catch (_) {
    return 'Sin conexión con GitHub';
  } finally {
    c.close();
  }
}

/// Informe de diagnóstico en texto (sin claves, tokens ni MAC).
Future<String?> exportDiagnostics(Session s) async {
  final b = StringBuffer('Kairo $kVersion · diagnóstico · ${DateTime.now()}\n${Platform.operatingSystemVersion}\n\n');
  try {
    b.writeln('== Autodiagnóstico ==');
    for (final l in await s.client.diag()) {
      b.writeln(l);
    }
    b.writeln('\n== IAs ==');
    for (final p in await s.client.ql('analytics', 'providers')) {
      b.writeln('${p['name']}: ${p['status']} · hoy ${p['today']} · fallos ${p['fails']} · ${p['avgMs']} ms · ${p['lastError']}');
    }
    b.writeln('\n== Ajustes (sin secretos) ==');
    final st = await s.client.q('settings_get');
    st.remove('custom');
    b.writeln(const JsonEncoder.withIndent('  ').convert(st));
  } catch (_) {
    b.writeln('(PC sin conexión: solo datos locales)');
  }
  b.writeln('\n== Errores recientes ==');
  for (final l in ErrorLog.recent(80)) {
    b.writeln(l);
  }
  final txt = b.toString().replaceAll(RegExp(r'([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}'), '[MAC oculta]');
  final n = DateTime.now();
  final name = 'kairo_diagnostico_${n.year}${n.month.toString().padLeft(2, '0')}${n.day.toString().padLeft(2, '0')}_${n.hour}${n.minute}.txt';
  try {
    final Directory dir;
    if (Platform.isWindows) {
      dir = Directory([Platform.environment['USERPROFILE'], 'Documents', 'Kairo'].join(Platform.pathSeparator));
    } else {
      dir = await getApplicationDocumentsDirectory();
    }
    await dir.create(recursive: true);
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsString(txt);
    if (Platform.isAndroid) await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    return f.path;
  } catch (_) {
    return null;
  }
}

// ─────────────── Copia cifrada con contraseña ───────────────

class SecureBackupSection extends StatelessWidget {
  const SecureBackupSection({super.key});

  Future<String?> _ask(BuildContext context, {required bool twice}) async {
    final a = TextEditingController(), b = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: KText(twice ? 'Contraseña de la copia' : 'Contraseña'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, obscureText: true, autofocus: true, decoration: InputDecoration(labelText: tr('Contraseña (mín. 8 caracteres)'))),
            if (twice) ...[
              const SizedBox(height: 8),
              TextField(controller: b, obscureText: true, decoration: InputDecoration(labelText: tr('Repite la contraseña'))),
              const SizedBox(height: 10),
              KText('Si la olvidas, la copia no se puede abrir: nadie puede recuperarla.', style: dim(ctx, 12)),
            ],
          ]),
        ),
        actions: [
          Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx, false)),
          Btn('Continuar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    final pw = a.text, pw2 = b.text;
    a.dispose();
    b.dispose();
    if (ok != true) return null;
    if (pw.length < 8) {
      if (context.mounted) toast(context, 'La contraseña debe tener al menos 8 caracteres');
      return null;
    }
    if (twice && pw != pw2) {
      if (context.mounted) toast(context, 'Las contraseñas no coinciden');
      return null;
    }
    return pw;
  }

  @override
  Widget build(BuildContext context) => Section('Copia cifrada con contraseña',
          note: 'AES-256-GCM. Incluye chats, memoria, notas, recetas, tareas y ajustes. Nunca incluye claves de API ni dispositivos vinculados.', [
        SettingRow('Crear copia cifrada', sub: 'Se guarda en Documentos\Kairo (cópiala a un USB o a la nube).', icon: KI.lock,
            trailing: Btn('Crear', small: true, kind: BtnKind.primary, onTap: () async {
              final pw = await _ask(context, twice: true);
              if (pw == null) return;
              try {
                final out = await SecureBackup.export(pw, [Platform.environment['USERPROFILE'], 'Documents', 'Kairo'].join(Platform.pathSeparator));
                if (context.mounted) toast(context, 'Copia cifrada guardada: $out');
              } catch (e) {
                if (context.mounted) toast(context, 'No se pudo crear la copia');
              }
            })),
        SettingRow('Restaurar copia cifrada', sub: 'Lo actual se guarda antes en %APPDATA%\Kairo\antes_de_restaurar.', icon: KI.restore,
            trailing: Btn('Restaurar', small: true, onTap: () async {
              final f = await FilePicker.pickFiles(dialogTitle: 'Copia de Kairo (.kbk)');
              if (f.isEmpty || !context.mounted) return;
              final pw = await _ask(context, twice: false);
              if (pw == null) return;
              try {
                final n = await SecureBackup.import(f.first.path ?? '', pw);
                if (context.mounted) toast(context, 'Restaurados $n chats y tus datos. Reinicia Kairo para aplicarlo.');
              } on StateError catch (e) {
                if (context.mounted) toast(context, e.message);
              } catch (_) {
                if (context.mounted) toast(context, 'No se pudo restaurar');
              }
            })),
      ]);
}
