import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

/// CPU, RAM y tiempo encendido leídos directamente de Windows (kernel32), sin lanzar procesos.
/// Coste: microsegundos, frente a ~0,5 s y ~40 MB de un PowerShell por consulta.
class SysInfo {
  SysInfo._();
  static final instance = SysInfo._();

  late final _k = DynamicLibrary.open('kernel32.dll');
  late final _times = _k.lookupFunction<Int32 Function(Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>), int Function(Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>)>('GetSystemTimes');
  late final _mem = _k.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('GlobalMemoryStatusEx');
  late final _tick = _k.lookupFunction<Uint64 Function(), int Function()>('GetTickCount64');

  int _idle = 0, _total = 0;

  /// Uso de CPU desde la llamada anterior (la primera vez mide 200 ms).
  Future<double> cpu() async {
    Future<(int, int)> read() async {
      if (Platform.isLinux) {
        // /proc/stat: cpu user nice system idle iowait irq softirq steal
        final f = (await File('/proc/stat').readAsLines()).first.split(RegExp(r'\s+')).skip(1).map(int.tryParse).whereType<int>().toList();
        return (f[3] + (f.length > 4 ? f[4] : 0), f.fold<int>(0, (a, b) => a + b));
      }
      if (Platform.isMacOS) {
        final r = await Process.run('ps', ['-A', '-o', '%cpu']);
        final sum = '${r.stdout}'.split('\n').skip(1).map((e) => double.tryParse(e.trim()) ?? 0).fold<double>(0, (a, b) => a + b);
        final busy = (sum / Platform.numberOfProcessors).clamp(0, 100) * 10;
        return (1000 - busy.round(), 1000); // muestra instantánea
      }
      final p = calloc<Uint64>(3);
      try {
        _times(p, p + 1, p + 2);
        return (p[0], p[1] + p[2]); // idle, kernel (incluye idle) + user
      } finally {
        calloc.free(p);
      }
    }

    var (i0, t0) = (_idle, _total);
    if (t0 == 0) {
      (i0, t0) = await read();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final (i1, t1) = await read();
    _idle = i1;
    _total = t1;
    final dt = t1 - t0, di = i1 - i0;
    return dt <= 0 ? 0 : ((dt - di) * 100 / dt).clamp(0, 100).toDouble();
  }

  /// (usada MB, total MB)
  (int, int) ram() {
    if (Platform.isLinux) {
      final m = <String, int>{};
      for (final l in File('/proc/meminfo').readAsLinesSync()) {
        final x = RegExp(r'^(\w+):\s+(\d+)').firstMatch(l);
        if (x != null) m[x[1]!] = int.parse(x[2]!);
      }
      final t = m['MemTotal'] ?? 0, av = m['MemAvailable'] ?? 0;
      return ((t - av) ~/ 1024, t ~/ 1024);
    }
    if (Platform.isMacOS) {
      final t = int.tryParse('${Process.runSync('sysctl', ['-n', 'hw.memsize']).stdout}'.trim()) ?? 0;
      final vm = '${Process.runSync('vm_stat', []).stdout}';
      int pages(String k) => int.tryParse(RegExp('$k:\\s+(\\d+)').firstMatch(vm)?[1] ?? '') ?? 0;
      final ps = int.tryParse(RegExp(r'page size of (\d+)').firstMatch(vm)?[1] ?? '') ?? 4096;
      final free = (pages('Pages free') + pages('Pages inactive') + pages('Pages speculative')) * ps;
      return ((t - free) ~/ (1 << 20), t ~/ (1 << 20));
    }
    // MEMORYSTATUSEX: dwLength(4) dwMemoryLoad(4) ullTotalPhys(8) ullAvailPhys(8) ... = 64 bytes
    final p = calloc<Uint8>(64);
    try {
      p.cast<Uint32>().value = 64;
      _mem(p);
      final total = (p + 8).cast<Uint64>().value, avail = (p + 16).cast<Uint64>().value;
      return ((total - avail) ~/ (1 << 20), total ~/ (1 << 20));
    } finally {
      calloc.free(p);
    }
  }

  int uptimeMin() {
    if (Platform.isWindows) return _tick() ~/ 60000;
    try {
      if (Platform.isLinux) return double.parse(File('/proc/uptime').readAsStringSync().split(' ').first) ~/ 60;
      final b = RegExp(r'sec = (\d+)').firstMatch('${Process.runSync('sysctl', ['-n', 'kern.boottime']).stdout}');
      if (b != null) return (DateTime.now().millisecondsSinceEpoch ~/ 1000 - int.parse(b[1]!)) ~/ 60;
    } catch (_) {}
    return 0;
  }

  /// Equipo modesto: pocos núcleos o poca memoria (para activar el modo ligero por defecto).
  bool get lowSpec {
    return Platform.numberOfProcessors <= 4 || ram().$2 <= 8 * 1024;
  }

  Future<Map<String, Object?>> snapshot() async {
    final c = await cpu();
    final (used, total) = ram();
    final up = uptimeMin();
    return {
      'ok': true,
      'message': 'CPU ${c.round()} % · RAM ${(used / 1024).toStringAsFixed(1)}/${(total / 1024).toStringAsFixed(0)} GB',
      'cpu_percent': c.round(),
      'ram_used_mb': used,
      'ram_total_mb': total,
      'uptime_min': up,
    };
  }
}
