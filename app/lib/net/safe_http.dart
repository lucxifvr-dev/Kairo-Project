import 'dart:async';
import 'dart:io';

/// Cliente web que solo llega a internet: nunca a esta PC ni a la red local. La comprobación se hace sobre la dirección
/// IP a la que de verdad se conecta, en cada salto, así que no la esquivan ni las redirecciones ni un DNS que cambie.
HttpClient publicHttp({Duration timeout = const Duration(seconds: 12)}) => HttpClient()
  ..connectionTimeout = timeout
  ..findProxy = ((_) => 'DIRECT')
  ..connectionFactory = (u, _, __) async {
    final ip = await publicAddress(u.host);
    if (ip == null || (u.scheme != 'http' && u.scheme != 'https')) throw const SocketException('solo direcciones de internet');
    final task = await Socket.startConnect(ip, u.port);
    if (u.scheme == 'http') return task;
    // El certificado se comprueba con el nombre de la web, no con la IP.
    return ConnectionTask.fromSocket(task.socket.then((s) => SecureSocket.secure(s, host: u.host)), task.cancel);
  };

/// Dirección pública de [host], o null si es esta PC, la red local o no existe.
Future<InternetAddress?> publicAddress(String host) async {
  final h = host.toLowerCase();
  if (h.isEmpty || h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local') || h.endsWith('.ts.net')) return null;
  final ip = InternetAddress.tryParse(h);
  if (ip != null) return privateAddress(ip) ? null : ip;
  try {
    final all = await InternetAddress.lookup(h).timeout(const Duration(seconds: 10));
    if (all.isEmpty || all.any(privateAddress)) return null;
    return all.where((a) => a.type == InternetAddressType.IPv4).firstOrNull ?? all.first;
  } catch (_) {
    return null;
  }
}

bool privateAddress(InternetAddress a) {
  if (a.isLoopback || a.isLinkLocal || a.isMulticast) return true;
  final b = a.rawAddress;
  if (b.length == 16) {
    // IPv4 dentro de IPv6 (::ffff:a.b.c.d y 64:ff9b::a.b.c.d): se mira la parte IPv4.
    final mapped = b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    final nat64 = b[0] == 0 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b;
    if (mapped || nat64) return privateAddress(InternetAddress.fromRawAddress(b.sublist(12)));
    return (b[0] & 0xfe) == 0xfc || b.sublist(0, 12).every((x) => x == 0); // única local, :: o IPv4 antigua
  }
  return b[0] == 0 || b[0] == 10 || b[0] == 127 || b[0] >= 224 || (b[0] == 169 && b[1] == 254) || (b[0] == 192 && b[1] == 168) ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
}

/// Marca de Windows «vino de internet»: al abrirlo, SmartScreen y Office lo tratan con cuidado.
Future<void> markFromWeb(String path) async {
  if (!Platform.isWindows) return;
  try {
    await File('$path:Zone.Identifier').writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
  } catch (_) {}
}
