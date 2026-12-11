import '../app_paths.dart';
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart' show sha256;
import 'dart:io';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../net/secure_backup.dart';
import 'package:share_plus/share_plus.dart';
import '../error_log.dart';
import 'app.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'tray.dart' show KTray;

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

const kVersion = '1.2.0';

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

/// Único sitio del que salen las actualizaciones.
const _repo = 'lucxifvr-dev/Kairo-Project';

/// Busca una versión nueva. En Windows, si hay instalador, enseña las novedades y ofrece instalarlo.
Future<String> findUpdate(BuildContext context, Session s) async {
  if (Platform.isWindows) {
    final rel = await latestRelease(s);
    if (rel != null && context.mounted) return _offerWindowsUpdate(context, rel);
  }
  return checkUpdate(s);
}

/// Consulta la última versión publicada en GitHub Releases (gratis, sin cuenta).
Future<String> checkUpdate(Session s, {bool openNow = true}) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final rq = await c.getUrl(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'));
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
      return 'Nueva versión $tag disponible (abierta en el navegador)';
    }
    if (Platform.isAndroid) {
      // El APK de la release: el navegador lo descarga y Android pide instalarlo encima (se conservan los datos).
      final apk = [for (final x in (j['assets'] as List? ?? const [])) '${(x as Map)['browser_download_url'] ?? ''}']
          .firstWhere((u) => u.startsWith('https://github.com/$_repo/releases/download/') && u.endsWith('.apk'), orElse: () => page);
      if (openNow && apk.startsWith('https://github.com/')) {
        await const MethodChannel('kairo/sys').invokeMethod<bool>('openUrl', {'url': apk});
        return 'Descargando Kairo $tag: abre el archivo al terminar para instalarlo';
      }
      return 'Nueva versión $tag disponible';
    }
    return 'Nueva versión $tag disponible: $page';
  } catch (_) {
    return 'Sin conexión con GitHub';
  } finally {
    c.close();
  }
}

/// Última release de GitHub si es más nueva que la instalada y trae instalador de Windows: (versión, notas, url, sha256?).
Future<(String, String, String, String?)?> latestRelease(Session s) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final rq = await c.getUrl(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'));
    rq.headers.set('User-Agent', 'kairo-app');
    final r = await rq.close().timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(await utf8.decodeStream(r)) as Map;
    final tag = '${j['tag_name'] ?? ''}';
    if (tag.isEmpty || !newerVersion(tag, kVersion)) return null;
    final asset = [for (final x in (j['assets'] as List? ?? const [])) x as Map]
        .where((a) => '${a['name']}'.toLowerCase().startsWith('kairo-setup') && '${a['name']}'.toLowerCase().endsWith('.exe'))
        .firstOrNull;
    final dl = '${asset?['browser_download_url'] ?? ''}';
    if (!dl.startsWith('https://github.com/$_repo/releases/download/')) return null;
    final notes = '${j['body'] ?? ''}';
    // Huella publicada en las notas (línea «sha256  Kairo-Setup-x.exe»), si la hay.
    final sha = RegExp('([0-9a-f]{64})\\s+${RegExp.escape('${asset!['name']}')}', caseSensitive: false).firstMatch(notes)?[1];
    return (tag, notes, dl, sha?.toLowerCase());
  } catch (_) {
    return null;
  } finally {
    c.close();
  }
}

/// Enseña las novedades y, si el usuario quiere, descarga el instalador, comprueba su huella y lo ejecuta.
Future<String> _offerWindowsUpdate(BuildContext context, (String, String, String, String?) rel) async {
  final (tag, notes, url, sha) = rel;
  if (sha == null) return 'Kairo $tag está disponible, pero sin huella para comprobarla: descárgalo tú desde GitHub';
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => KDialog(
      title: Text(tr('Kairo $tag disponible')),
      content: SizedBox(
        width: 480,
        height: 320,
        child: SingleChildScrollView(child: SelectableText(notes.trim().isEmpty ? 'Sin notas de la versión.' : notes.trim(), style: body(ctx, 13))),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Más tarde'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Instalar ahora'))),
      ],
    ),
  );
  if (go != true) return 'Kairo $tag disponible';
  if (context.mounted) toast(context, 'Descargando Kairo $tag…');
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final r = await (await c.getUrl(Uri.parse(url))).close();
    if (r.statusCode != 200) return 'No se pudo descargar (${r.statusCode})';
    final bytes = <int>[];
    await for (final ch in r) {
      bytes.addAll(ch);
      if (bytes.length > 300 * 1024 * 1024) return 'Descarga demasiado grande';
    }
    if (sha256.convert(bytes).toString() != sha) return 'La huella del instalador no coincide: no se instala';
    // Carpeta nueva con nombre al azar: nadie puede dejar preparado otro programa en su sitio.
    final f = File('${(await Directory.systemTemp.createTemp('kairo')).path}${Platform.pathSeparator}Kairo-Setup.exe');
    await f.writeAsBytes(bytes, flush: true);
    // El instalador cierra Kairo, lo actualiza y lo vuelve a abrir (Windows pedirá permiso de administrador).
    final r2 = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command',
      "Start-Process -FilePath '${f.path.replaceAll("'", "''")}' -ArgumentList '/SILENT','/SUPPRESSMSGBOXES','/NORESTART'"]);
    if (r2.exitCode != 0) return 'No se instaló: Windows no dio permiso';
    await KTray.instance.quit();
    return 'Instalando…';
  } catch (_) {
    return 'No se pudo descargar la actualización';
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
      dir = Directory([userHome, 'Documents', 'Kairo'].join(Platform.pathSeparator));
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

Future<String?> _ask(BuildContext context, {required bool twice}) async {
  final a = TextEditingController(), b = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => KDialog(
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

Future<void> exportSecureBackup(BuildContext context) async {
  final pw = await _ask(context, twice: true);
  if (pw == null) return;
  try {
    final out = await SecureBackup.export(pw, [userHome, 'Documents', 'Kairo'].join(Platform.pathSeparator));
    if (context.mounted) toast(context, 'Copia guardada en $out');
  } catch (_) {
    if (context.mounted) toast(context, 'No se pudo crear la copia');
  }
}

Future<void> importSecureBackup(BuildContext context) async {
  final f = await FilePicker.pickFiles(dialogTitle: 'Copia de Kairo (.kbk)');
  if (f.isEmpty || !context.mounted) return;
  final pw = await _ask(context, twice: false);
  if (pw == null) return;
  try {
    final n = await SecureBackup.import(f.first.path ?? '', pw);
    if (context.mounted) toast(context, 'Recuperadas $n conversaciones y tus datos. Cierra Kairo y ábrelo otra vez.');
  } on StateError catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (_) {
    if (context.mounted) toast(context, 'No se pudo abrir la copia');
  }
}
