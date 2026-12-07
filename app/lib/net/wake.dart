
/// Separa "enciende la PC y luego abre Spotify" en (encender, tarea para después).
({bool wake, String task}) parseWake(String text) {
  final t = text.trim();
  final m = RegExp(
          r'\b(?:enci[eé]nd(?:e|eme|as|a)|encender|pr[eé]nd(?:e|eme|as|a)|prender|despi[eé]rta(?:me)?|arranca)\s+(?:la\s+|mi\s+|el\s+)?(?:pc|computadora|compu|ordenador|equipo)\b',
          caseSensitive: false)
      .firstMatch(t);
  if (m == null) return (wake: false, task: t);
  final lead = RegExp(
      r'^[\s,.;:]*(?:y\s+|luego\s+|despu[eé]s\s+|entonces\s+|cuando\s+(?:est[eé]|ya\s+est[eé])\s+(?:encendida|lista|prendida)\s*[,:]?\s*|cuando\s+(?:enciendas|prendas|encienda|prenda)(?:\s+(?:la\s+)?(?:pc|compu|computadora))?\s*[,:]?\s*)*',
      caseSensitive: false);
  final task = t.substring(m.end).replaceFirst(lead, '').trim();
  return (wake: true, task: task.length >= 3 ? task : '');
}

