import 'dart:io';

/// Tipo de equipo del anfitrión: portátil o sobremesa (1.2.1).
/// Se detecta una vez al arrancar, sin red ni IA, y se guarda en memoria.
///  · Windows: tipo de chasis SMBIOS (Win32_SystemEnclosure) + si hay batería.
///  · Linux: /sys/class/dmi/id/chassis_type + /sys/class/power_supply/BAT*.
///  · macOS: el modelo (MacBook…) que da sysctl.
enum DeviceKind { laptop, desktop, unknown }

class Hardware {
  static DeviceKind kind = DeviceKind.unknown;
  static String detail = '';
  static Future<void>? _job;

  // Códigos SMBIOS de chasis portátil: 8 Portable, 9 Laptop, 10 Notebook, 11 Hand Held,
  // 14 Sub Notebook, 30 Tablet, 31 Convertible, 32 Detachable. Sobremesa: 3-7, 13, 15, 16, 35, 36.
  static const _laptopCodes = {8, 9, 10, 11, 14, 30, 31, 32};
  static const _desktopCodes = {3, 4, 5, 6, 7, 13, 15, 16, 24, 35, 36};

  /// Clasifica a partir de los códigos de chasis y de si hay batería (función pura, se prueba).
  static DeviceKind classify(List<int> chassis, bool? hasBattery) {
    if (chassis.any(_laptopCodes.contains)) return DeviceKind.laptop;
    if (chassis.any(_desktopCodes.contains)) return hasBattery == true ? DeviceKind.laptop : DeviceKind.desktop;
    if (hasBattery == true) return DeviceKind.laptop;
    if (hasBattery == false) return DeviceKind.desktop;
    return DeviceKind.unknown;
  }

  static Future<void> detect() => _job ??= _detect();

  static Future<void> _detect() async {
    try {
      if (Platform.isWindows) {
        final r = await Process.run('powershell', [
          '-NoProfile', '-NonInteractive', '-Command',
          r'$c=(Get-CimInstance Win32_SystemEnclosure).ChassisTypes -join ",";'
              r'$b=[bool](Get-CimInstance Win32_Battery);'
              r'$m=(Get-CimInstance Win32_ComputerSystem).Model;'
              r'"$c|$b|$m"',
        ]).timeout(const Duration(seconds: 20));
        final p = '${r.stdout}'.trim().split('|');
        final codes = p[0].split(',').map((e) => int.tryParse(e.trim())).whereType<int>().toList();
        kind = classify(codes, p.length > 1 ? p[1].toLowerCase() == 'true' : null);
        detail = _clean(p.length > 2 ? p[2] : '');
      } else if (Platform.isLinux) {
        final f = File('/sys/class/dmi/id/chassis_type');
        final codes = [if (f.existsSync()) int.tryParse(f.readAsStringSync().trim())].whereType<int>().toList();
        final ps = Directory('/sys/class/power_supply');
        final bat = ps.existsSync() && ps.listSync().any((e) => e.path.split('/').last.startsWith('BAT'));
        kind = classify(codes, bat);
        final n = File('/sys/class/dmi/id/product_name');
        detail = _clean(n.existsSync() ? n.readAsStringSync() : '');
      } else if (Platform.isMacOS) {
        final r = await Process.run('sysctl', ['-n', 'hw.model']);
        detail = '${r.stdout}'.trim();
        kind = detail.isEmpty ? DeviceKind.unknown : (detail.contains('Book') ? DeviceKind.laptop : DeviceKind.desktop);
      }
    } catch (_) {
      kind = DeviceKind.unknown;
    }
  }

  static String get label => switch (kind) {
        DeviceKind.laptop => 'portátil',
        DeviceKind.desktop => 'PC de sobremesa',
        DeviceKind.unknown => 'desconocido',
      };

  /// Texto que se añade a las instrucciones de la IA para adaptar las respuestas.
  static String get promptHint => switch (kind) {
        DeviceKind.laptop => ' El equipo es un PORTÁTIL: tiene batería, pantalla integrada (el brillo suele poder cambiarse) y '
            'touchpad; si se habla de cerrar la tapa o de batería, tenlo en cuenta y prefiere suspender a apagar si se queda sin batería.',
        DeviceKind.desktop => ' El equipo es un PC DE SOBREMESA: no tiene batería (no la menciones), el brillo de monitores externos '
            'normalmente no se puede cambiar por software, y suele quedarse siempre enchufado.',
        DeviceKind.unknown => '',
      };

  /// Quita los textos genéricos de fábrica («To be filled by O.E.M.», «System Product Name»…).
  static String _clean(String m) =>
      RegExp(r'o\.?e\.?m|system product name|default string|not specified|^\s*$', caseSensitive: false).hasMatch(m) ? '' : m.trim();

  static Map<String, dynamic> toJson() => {'kind': kind.name, 'label': label, if (detail.isNotEmpty) 'model': detail};
}
