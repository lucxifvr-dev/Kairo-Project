import 'dart:io';

/// Carpeta base de datos de la app en cada sistema (dentro va «Kairo»).
/// Windows: %APPDATA% · macOS: ~/Library/Application Support · Linux: $XDG_CONFIG_HOME o ~/.config.
/// En el móvil se mantiene la carpeta de siempre para no perder datos ya guardados.
String get appDataBase {
  final e = Platform.environment;
  // Versión portable: con «portable.txt» junto al programa, los datos van en «data» a su lado (p. ej. en un USB).
  final port = portableDir;
  if (port != null) return port;
  if (Platform.isWindows) return e['APPDATA'] ?? Directory.systemTemp.path;
  final home = e['HOME'];
  if (home != null && Platform.isMacOS) return '$home/Library/Application Support';
  if (home != null && Platform.isLinux) return e['XDG_CONFIG_HOME'] ?? '$home/.config';
  return Directory.systemTemp.path;
}

/// Carpeta personal del usuario.
String get userHome => Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? Directory.systemTemp.path;

String? _portable;
bool _portableChecked = false;

/// Carpeta de datos de la versión portable, o null si es una instalación normal.
String? get portableDir {
  if (_portableChecked) return _portable;
  _portableChecked = true;
  if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return null;
  try {
    final dir = File(Platform.resolvedExecutable).parent.path;
    if (File('$dir${Platform.pathSeparator}portable.txt').existsSync()) {
      _portable = '$dir${Platform.pathSeparator}data';
      Directory(_portable!).createSync(recursive: true);
    }
  } catch (_) {}
  return _portable;
}

/// Modo seguro: Kairo falló al arrancar 3 veces seguidas. Se arranca sin los vigilantes de fondo
/// (música, reglas, portapapeles, salud) para que se pueda abrir y revisar.
bool safeMode = false;

File get _bootFile => File('$appDataBase${Platform.pathSeparator}Kairo${Platform.pathSeparator}boot.txt');

/// Se llama al arrancar: cuenta los arranques sin terminar. A partir de 3, modo seguro.
void bootBegin() {
  if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
  try {
    final f = _bootFile;
    final n = f.existsSync() ? int.tryParse(f.readAsStringSync().trim()) ?? 0 : 0;
    safeMode = n >= 3;
    f.parent.createSync(recursive: true);
    f.writeAsStringSync('${n + 1}');
  } catch (_) {}
}

/// Se llama cuando Kairo lleva un rato funcionando bien: el contador vuelve a cero.
void bootOk() {
  try {
    _bootFile.writeAsStringSync('0');
  } catch (_) {}
}
