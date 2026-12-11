# Registro de cambios

## 1.2.0
- **Diseño nuevo** en la PC y el móvil: Inicio, Controles, Reglas y Ajustes; temas Ónix y Platino; interfaz en inglés.
- **Rendimiento**: Skia en Windows en vez de Impeller, capas propias para fondo y paneles, y pausa completa al ocultarse.
- **Seguridad**: origen fijo de las actualizaciones con huella obligatoria, identidad de la PC por id, rechazo de conexiones
  desde webs, cliente web que valida la IP real, lista de tipos que se pueden abrir, zips comprobados, PIN con espera
  creciente, carpeta protegida del Guardián y permisos mínimos en GitHub Actions.

Notas completas de la versión: [ACTUALIZACION-1.2.0.md](ACTUALIZACION-1.2.0.md). Incluye también lo que iba a ser la 1.1.1 (Guardián).

- **Linux y macOS** (anfitrión): volumen, música, portapapeles, energía, bloqueo, carpetas, programas básicos, archivos
  y estado del sistema con las herramientas de cada sistema. Icono en la bandeja con menú nativo. Se compilan gratis
  en GitHub Actions al publicar una release (`.tar.gz` para Linux con `instalar.sh`, `.dmg` sin firma para macOS).
  El control de pantalla, el touchpad, AnyDesk, el Guardián y la limpieza siguen siendo solo de Windows.
- **Android**: mosaicos en los ajustes rápidos (Bloquear PC, Detener todo, Encender PC, Hablar con Kairo), atajos al
  mantener pulsado el icono (también para Google Assistant: «Ok Google, abre Bloquear PC en Kairo») y dos widgets
  nuevos: mínimo 1×1 (estado y encender) y mando 4×1 (música, silencio y bloquear).
- **Descargar en la PC**: comparte un enlace con Kairo → «Descargar en la PC» (va a Descargas/Kairo y no se abre solo).
  «Abrir en la PC» ya no pasa por la IA.
- **Avisos al móvil**: cuando alguien desbloquea la PC o inicia sesión, disco casi lleno, batería baja y CPU al máximo.
- **Resumen semanal** los lunes, calculado en la PC sin gastar tokens.
- **Limpieza de la PC** (Windows): «limpia mi PC» mide primero lo que se liberaría (temporales, Papelera, miniaturas)
  y pide confirmación antes de borrar.
- **Actualización del APK** desde GitHub: aviso una vez al día y descarga con un toque.
- **Paleta «Sistema»**: toma el color de acento de Windows o de Material You (Android 12+).
- Animación de arranque con la marca.
- Wake-on-LAN revisado: el paquete se comprueba con una prueba que lo envía por la red local de verdad.

### Guardián de Kairo (incluido en 1.2.0)
- **Guardián de Kairo**: servicio de Windows opcional (≈4 MB de RAM, 0 % de CPU en reposo). Mantiene Tailscale conectado
  (abre su app si hace falta) y acepta órdenes firmadas del móvil para **abrir Kairo** o **apagar, reiniciar, suspender
  o cancelar el apagado** aunque Kairo esté cerrado. Funciona por la red local y por Tailscale.
- Kairo arranca con Windows directamente en la bandeja (`--minimized`).
- El instalador pasa a `Program Files` (necesario para un servicio seguro), abre en el cortafuegos solo lo justo
  (Kairo TCP 8765 desde Tailscale; Guardián UDP 8767 desde la red local y Tailscale) y lo quita todo al desinstalar.

## 1.1.0

### Novedades

**Chats**: fijar, renombrar, archivar (menú ⋯ o clic derecho; pulsación larga en el móvil), incógnito (no se guarda ni crea
recuerdos), borrado automático (desactivado por defecto), «ver qué se envió a la IA», botón «¿Por qué?» en errores,
vista previa de capturas, leer en voz alta y copiar respuestas.

**Comandos con barra** (instantáneos, sin IA): `/vol 40 /silencio /pausa /sig /ant /nota … /notas /recordar 18:30 … /recordar 20m …
/temporizador 10 /pomodoro /clima ciudad /sistema /red /audio [nombre] /colgadas /receta nombre /mañana /ayuda`.

**Herramientas nuevas para la IA**: monitor del sistema, estado de red, brillo (solo pantallas que lo permiten), luz nocturna,
salida de audio, programas colgados y cerrarlos (con confirmación; procesos del sistema protegidos), plan de energía,
portapapeles (escribir), clima (Open-Meteo), leer Word y PDF (PDF con OCR de Windows), notas, recordatorios, temporizadores,
pomodoro, avisos «cuando termine X» con tarea encadenada opcional («…y luego haz Y»), recetas/modos, AnyDesk, Spotify.

**Panel de control** (icono de medidor): monitor en vivo, red, mando a distancia (volumen, multimedia, salida de audio, brillo,
energía), modos y recetas (Modo juego, Después de jugar, Modo estudio, Modo dormir; editables), temporizadores, notas,
analítica de IAs (7 días, latencia, fallos) y tus estadísticas (órdenes, racha, hora más activa, acciones más usadas).

**IA**: elección según la tarea, Ollama automático si las demás fallan, memoria que propone (nunca guarda sin tu OK),
tonos (breve, amable, terminal, profesor, enséñame), instrucciones propias, comparar dos IAs, ocultar datos sensibles
(correos, teléfonos, tarjetas, IBAN) antes de enviar, resumen de la mañana diario.

**Móvil**: dictado por voz, modo manos libres (escucha → PC → lee la respuesta), notificaciones con «Permitir/Rechazar»,
huella para abrir la app y aprobar acciones, ver la pantalla de la PC + touchpad + teclado, enviar/traer archivos,
portapapeles en ambos sentidos, «Compartir con Kairo» desde cualquier app, widget de pantalla de inicio
(Encender, Chat, Mando, Detener), icono alternativo (Carmesí, Claro, Mono).

**PC**: bienvenida en 5 pasos, bandeja del sistema (cerrar = sigue activo para el móvil; «Salir» desde la bandeja),
PIN de Kairo con bloqueo por inactividad, historial de sesiones y alerta de intentos fallidos, copia cifrada con contraseña
(AES-256-GCM + PBKDF2, sin claves de API), buscar actualizaciones (GitHub Releases), exportar diagnóstico.

**Diseño**: 5 paletas (Carmesí por defecto), modo compacto, animaciones suaves (se pueden reducir), sonidos sutiles,
brillo de marca, firma del autor, inglés completo de la interfaz (y la IA responde en inglés).

### Configuración que necesita un paso del usuario
- **Clima**: Ajustes › Personalización › Ciudad.
- **Spotify**: Ajustes › IAs y límites › Spotify (crear app gratis en developer.spotify.com, URI `http://127.0.0.1:8899/callback`).
  Con cuenta Free la API no reproduce: Kairo busca y abre la canción en la app.
- **Ver pantalla / touchpad desde el móvil**: activar en la PC (Ajustes › Seguridad › Control remoto avanzado).
- **AnyDesk**: instalarlo (gratis) y activar en la PC «Aceptar AnyDesk pedido desde el móvil». En el móvil, botón «AnyDesk».
  Lo más seguro a largo plazo: «Acceso no vigilado» de AnyDesk con su propia contraseña.
- **Controlar la PC desde fuera**: encendida → Tailscale (chat, panel, pantalla, archivos, AnyDesk). Apagada → botón Encender:
  en casa por Wake-on-LAN; fuera, a través de la TV box en modo puente.

### Pruebas
- `flutter analyze`: 0 errores/avisos. `flutter test`: 31 pruebas OK.
- Herramientas nuevas ejecutadas en un PC real: sistema, red, salidas de audio, colgados, clima, Word y PDF con OCR, protecciones
  (no cierra procesos del sistema, no lee fuera de las carpetas permitidas).
- Resumen de la mañana generado de principio a fin con IA real.
- `dart run tool/security_probe.dart` contra un anfitrión real: 25/25 (sin autenticar todo rechazado, token y código falsos,
  mensajes gigantes y malformados, rutas HTTP, bloqueo anti-fuerza bruta 429, registro de intentos).
- Copia cifrada creada y descifrada; contraseña incorrecta y archivo modificado rechazados.
- Windows y APK compilan; la app arranca sin errores; APK verificado con apksigner.

### Pendiente de probar en dispositivos reales
Voz, huella, widget, compartir, notificaciones con botones, iconos alternativos, ver pantalla/touchpad desde el móvil,
envío de archivos, AnyDesk, brillo (los monitores de escritorio no suelen permitirlo por software),
Spotify (requiere un Client ID propio) y la TV box.
