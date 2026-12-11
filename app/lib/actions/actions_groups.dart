part of 'actions.dart';

// ───────────── Herramientas por temas ─────────────
// Las descripciones de las herramientas viajan en cada petición y gastan el límite gratuito. Además, una IA pequeña que
// ve 20 herramientas acaba usando alguna aunque nadie se la pida. Por eso:
//  · una charla normal («hola», «¿cómo estás?») no lleva NINGUNA herramienta;
//  · una orden lleva solo las de su tema, más load_tools para pedir otro tema.

const _toolGroups = <String, Set<String>>{
  'volumen': {'set_volume', 'get_volume', 'media_control'},
  'abrir': {'open_app', 'open_installed_app', 'open_url', 'open_folder'},
  'energia': {'lock_screen', 'power_action', 'cancel_shutdown', 'monitor_off', 'sleep_timer'},
  'info': {'get_time', 'get_system_stats', 'get_disk_usage', 'get_weather', 'get_battery', 'get_device_type'},
  'memoria': {'remember', 'forget'},
  'pantalla': {
    'screen_read', 'screen_click', 'screen_type', 'screen_find', 'screen_scroll', 'screen_key', 'screen_capture', 'screen_click_at',
    'list_windows', 'screen_ocr', 'anydesk_connect', 'open_app', 'open_installed_app', 'open_url',
  },
  'archivos': {
    'list_dir', 'search_files', 'read_file', 'create_file', 'modify_file', 'delete_to_recycle', 'move_path', 'read_document', 'compare_documents',
    'find_large_files', 'find_duplicates', 'zip_files', 'unzip_file', 'organize_downloads', 'get_clipboard', 'set_clipboard', 'undo_last',
  },
  'musica': {
    'media_control', 'get_now_playing', 'get_lyrics', 'play_similar', 'listening_history', 'sleep_timer', 'spotify_play', 'spotify_control',
    'spotify_now', 'list_audio_outputs', 'set_audio_output', 'list_app_volumes', 'set_app_volume', 'list_microphones', 'set_microphone',
  },
  'sistema': {
    'set_brightness', 'open_night_light', 'set_power_plan', 'list_hung_apps', 'close_app', 'list_processes', 'clean_pc_preview', 'clean_pc',
    'disk_health', 'gpu_status', 'bluetooth', 'display_info', 'set_resolution', 'monitor_off', 'show_path', 'pc_usage_report', 'undo_last',
  },
  'programas': {'list_programs', 'check_updates', 'update_program', 'uninstall_program', 'startup_items', 'close_app'},
  'red': {'get_network_status', 'speed_test', 'speed_history', 'open_ports', 'wifi_devices', 'github_status', 'read_webpage'},
  'tareas': {
    'set_reminder', 'add_task', 'list_tasks', 'complete_task', 'delete_task', 'agenda', 'add_note', 'list_notes', 'delete_note', 'start_timer',
    'start_pomodoro',
  },
  'concentracion': {'focus_mode', 'start_pomodoro'},
  'automatizacion': {'create_rule', 'schedule_task', 'notify_when', 'run_recipe', 'presentation_mode'},
  'imagenes': {'generate_image'},
};

/// Palabras (sin tildes) que activan cada tema.
final _groupRx = <String, RegExp>{
  'volumen': RegExp(r'volumen|sonido|silenci|\bmute|pausa|reanuda|\bplay\b|siguiente cancion|cancion anterior|\bsub(e|i|a)(r|me|le|lo)*\b|\bbaj(a|e)(r|me|le|lo)*\b|volume'),
  'abrir': RegExp(r'\babr[aeio]|\blanza|\bejecuta|entra (a|en)\b|https?://|\bopen\b|\blaunch\b'),
  'energia': RegExp(r'bloquea|apaga|reinicia|suspend|hiberna|cancela el apagado|\block\b|shut ?down|restart'),
  'info': RegExp(r'que hora|la hora|\bfecha\b|que dia|\bclima|el tiempo|llueve|llover|temperatura|\bcpu|\bram\b|\bdisco|espacio|bateria|portatil|laptop|sobremesa|estado (de|del)|como (va|esta) (mi|la|el) pc|what time|weather|battery|disk'),
  'memoria': RegExp(r'acuerd|acord|recuerda\b|recuerdes|memoriza|no olvides|olvida|me llamo|mi nombre|remember|forget'),
  'pantalla': RegExp(r'pantalla|ventana|\bclic|\bclick|escribe en|escribele|manda(le)? un|envia(le)? un|whatsapp|anydesk|\bpulsa|navegador|busca en|\bscreen|window'),
  'archivos': RegExp(r'archivo|carpeta|documento|\bpdf|\bword\b|descargas|escritorio|\bzip|comprim|papelera|\bborra|\belimina|\bmueve|renombra|duplicad|portapapeles|deshaz|\bfile|folder|clipboard|\bdelete|\bundo'),
  'musica': RegExp(r'music|cancion|spotify|artista|\bletra|\bsuena|sonando|escuch|audio|altavo|auricular|microfono|volumen de|song|lyrics|playlist|\bmic\b'),
  'sistema': RegExp(r'brillo|energia|rendimiento|ahorro|colgad|\bcierr|\bcerr[ao]|proceso|\blimpi|salud del disco|\bgpu|grafica|bluetooth|resolucion|monitor|\bpath\b|uso (del|de la|de mi) pc|horas? de pantalla|luz nocturna|deshaz|va lent|muy lent|brightness|\bclean|\bundo'),
  'programas': RegExp(r'\binstal|desinstal|actualiza|programas|inicio de windows|arranca|winget|install|update|startup'),
  'red': RegExp(r'internet|\bred\b|wi-?fi|velocidad|puertos?\b|github|repositorio|https?://|pagina|\bweb\b|conexion|router|network|\bports?\b'),
  'tareas': RegExp(r'\btareas?\b|agenda|pendientes?\b|\bnotas?\b|\banota|recuerdame|recordatorio|temporizador|cronometro|pomodoro|\btask|\btimer|reminder'),
  'concentracion': RegExp(r'concentr|distrac|pomodoro|\bfocus'),
  'automatizacion': RegExp(r'cuando (se |el |la |un|llegue|abra|termine|vuelva)|cada (dia|noche|manana|hora|semana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d)|todos los dias|automat|\breglas?\b|rutina|receta|modo (juego|estudio|dormir|trabajo|presentacion)|avisame|programa (que|la|el|un|para)|every (day|week)|\brule'),
  'imagenes': RegExp(r'(crea|genera|haz|dibuj|disena|make|create|draw).{0,25}(imagen|dibujo|ilustracion|logo|foto|fondo|image|picture)|\bdibuja'),
};

/// Verbos de orden sin un tema claro: se envía solo load_tools para que la IA elija el tema.
final _orderRx = RegExp(r'^(por favor |kairo,? )?(pon|quita|activa|desactiva|cambia|haz|muestra|ensena|dime (cuant|que)|busca|encuentra|copia|crea|mira|revisa|comprueba|mide|set |show |find |turn )');

/// Respuestas cortas que continúan la orden anterior («sí», «hazlo», «y ahora al 50»).
final _followRx = RegExp(r'^(si|s[ií],|dale|ok|vale|claro|hazlo|hazla|adelante|otra vez|de nuevo|repite|y |ahora|tambien|mejor|no,|eso|ese|esa|al \d|yes|again)');

/// Frases que se refieren a algo ya hablado («volvelo a subir», «ponlo como estaba», «al máximo»).
final _refRx = RegExp(
    r'\b(volv|vuelv|pon|sub|baj|hac|hag|haz|quit|sac|cerr|cierr|abr|cambi|dej|activ|desactiv|apag|prend|encend|enciend|par|paus|repet|repit|borr|mand|pas|regres|devolv|devuelv)[a-z]*(lo|la|los|las|le|les)\b'
    r'|\b(volver|volve|vuelve|vuelvas|otra vez|de nuevo|como (estaba|antes)|igual que antes|lo mismo|a tope|al (maximo|minimo|tope|medio|\d+)|a la mitad|mas (alto|bajo|fuerte|despacio)|un poco (mas|menos))\b');

String _plain(String s) {
  const a = 'áàäâéèëêíìïîóòöôúùüûñ', b = 'aaaaeeeeiiiioooouuuun';
  return s.toLowerCase().split('').map((c) => a.contains(c) ? b[a.indexOf(c)] : c).join();
}

/// Temas que pide un mensaje. [prev] es el mensaje anterior del usuario: solo cuenta si este es una continuación corta.
Set<String> toolTopics(String text, [String prev = '']) {
  final t = _plain(text.trim());
  final on = {for (final g in _groupRx.entries) if (g.value.hasMatch(t)) g.key};
  if (prev.isNotEmpty && t.length < 90 && _refRx.hasMatch(t)) on.addAll(toolTopics(prev));
  if (on.isEmpty && prev.isNotEmpty && t.length < 60 && _followRx.hasMatch(t)) return toolTopics(prev);
  if (on.isEmpty && _orderRx.hasMatch(t)) return {'?'};
  return on;
}

/// Acciones que se explican solas: cuando salen bien no hace falta que la IA añada nada.
const _quickTools = {
  'set_volume', 'media_control', 'set_brightness', 'lock_screen', 'monitor_off', 'open_app', 'open_installed_app', 'open_url', 'open_folder',
  'set_power_plan', 'set_app_volume', 'set_audio_output', 'focus_mode', 'start_timer', 'add_task', 'add_note', 'remember', 'forget',
};

/// ¿La orden era una sola cosa y ya está hecha? Si pide varias («abre X y pon Y») o pregunta algo más, sigue la IA.
bool quickDone(String ask, List<String> tools) {
  final t = _plain(ask.trim());
  return t.length <= 90 &&
      tools.isNotEmpty &&
      tools.every(_quickTools.contains) &&
      !RegExp(r'[,;\n]|\b(y|e|luego|despues|ademas|tambien|cuando|si|and|then|por que|cuant[oa]s?|cual|que hora|explica|dime)\b').hasMatch(t);
}

String quickReply(List<String> labels) =>
    'Listo. ${labels.toSet().map((l) => l.replaceAll(RegExp(r'\s*\(comprobado\)'), '').trim()).map((l) => RegExp(r'[.!?…]$').hasMatch(l) ? l : '$l.').join(' ')}';

/// Mensaje anterior que da contexto a este. Con «volvelo a subir» sirve la última orden aunque haya un «gracias» en medio.
String contextAsk(List<String> asks) {
  if (asks.length < 2) return '';
  final before = asks.sublist(0, asks.length - 1).reversed.take(5);
  if (_refRx.hasMatch(_plain(asks.last))) {
    for (final a in before) {
      if (toolTopics(a).isNotEmpty) return a;
    }
  }
  return before.first;
}

/// ¿La IA afirma haber hecho algo en el PC? («¡Claro! Volumen al 100 % ya»). Se usa cuando NO llamó a ninguna herramienta.
bool claimsDone(String ask, String reply) {
  if (RegExp(r'^(muchas )?(gracias|gracais)').hasMatch(_plain(ask.trim()))) return false;
  var t = _plain(reply).replaceAll(RegExp(r'[^\p{L}\p{N}%.\s]', unicode: true), '').trim();
  if (t.length > 160) t = t.substring(0, 160);
  if (RegExp(r'\b(no (he |pude|puedo|lo)|todavia no|quieres que|necesito que)\b').hasMatch(t)) return false;
  return RegExp(r'(volumen|brillo|sonido|musica)\b.{0,25}(\bal? \d+|maximo|minimo|subid|bajad|ajustad|restablecid|silenciad|pausad)').hasMatch(t) &&
          RegExp(r'^(listo|hecho|claro|ok|ya|perfecto|por supuesto|he |acabo|volumen|brillo|sonido|musica|entendido|dale|de una)').hasMatch(t) ||
      RegExp(r'^(listo|hecho|claro|ok|ya|perfecto|por supuesto|entendido|dale)\b.{0,50}\b(abiert|cerrad|pausad|reanudad|bloquead|ajustad|subid|bajad|activad|desactivad|silenciad|borrad|eliminad|movid|apagad|reiniciad|anotad|programad)[oa]s?\b')
          .hasMatch(t) ||
      RegExp(r'\b(he|acabo de) (abiert|cerrad|pausad|bloquead|ajustad|subid|bajad|activad|desactivad|silenciad|borrad|eliminad|movid|apagad|abrir|cerrar|pausar|ajustar|subir|bajar|activar|desactivar|borrar|apagar)').hasMatch(t);
}

/// Herramientas que se envían (vacío = charla normal, sin herramientas). [calls]: lo que la IA ya usó en esta respuesta.
List<Map<String, dynamic>> _pickTools(String text, String prev, Iterable<(String, Map<String, dynamic>)> calls, bool force) {
  final on = toolTopics(text, prev);
  if (force) on.addAll({'?', if (prev.isNotEmpty) ...toolTopics(prev)});
  for (final (name, args) in calls) {
    if (name == 'load_tools') on.add(_plain('${args['group']}'));
  }
  if (on.isEmpty) return const [];
  // Leer y tocar la pantalla son las más pesadas: solo si el control de pantalla está activado.
  if (!Actions.screenEnabled.value) on.remove('pantalla');
  final names = {if (on.length > 1 || !on.contains('memoria')) 'load_tools', for (final g in on) ...?_toolGroups[g]};
  return [for (final d in Actions.declarations) if (names.contains(d['name'])) d];
}

final _groupActs = <_Act>[
  _Act('load_tools', 'Pide las herramientas de otro tema, solo si el usuario pidió algo del PC que no puedes hacer con las que ves.',
      (a) async {
    final g = _plain('${a['group'] ?? ''}');
    return _toolGroups.containsKey(g)
        ? ActionResult(true, 'Herramientas de $g listas', {'tools': _toolGroups[g]!.toList()})
        : ActionResult(false, 'Tema no válido. Usa: ${_toolGroups.keys.join(', ')}');
  }, props: {'group': {'type': 'string', 'enum': _toolGroups.keys.toList()}}, required: ['group']),
  _Act('remember', 'Guarda un dato que el usuario pide recordar sobre sí mismo (su nombre, un gusto…). No es un recordatorio con hora.', (a) async {
    final t = '${a['fact'] ?? ''}'.trim();
    final f = Actions.remember;
    if (t.length < 3 || f == null) return ActionResult(false, 'No hay nada que recordar');
    await f(t);
    return ActionResult(true, 'Recordado: $t');
  }, props: {'fact': {'type': 'string', 'description': 'Frase completa, p. ej. «El usuario se llama Ana»'}}, required: ['fact']),
  _Act('forget', 'Olvida un dato guardado en la memoria que contenga ese texto.', (a) async {
    final t = '${a['text'] ?? ''}'.trim();
    final f = Actions.forgetFact;
    if (t.length < 3 || f == null) return ActionResult(false, 'Indica qué olvidar');
    await f(t);
    return ActionResult(true, 'Olvidado: $t');
  }, props: {'text': {'type': 'string'}}, required: ['text']),
];
