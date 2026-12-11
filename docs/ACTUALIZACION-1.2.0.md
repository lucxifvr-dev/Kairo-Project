# Kairo 1.2.0

La actualización más grande de Kairo desde su lanzamiento. Todo sigue siendo **gratis**, sin servicios de pago y con tus datos en tu PC.

## Destacado
- **Diseño nuevo de principio a fin**, en la PC y en el móvil: cristal, metal y una línea de luz que marca el momento actual. Tema oscuro «Ónix» y claro «Platino».
- **Inicio:** una sola pantalla con lo que has hecho hoy, lo que viene y la caja para pedir algo. **Controles** (sonido por programa, pantalla, audio, energía y modos), **Reglas** y **Ajustes** con buscador.
- **Mucho más ligera:** en un equipo con gráfica integrada, la memoria reservada baja de unos 570 MB a unos 130 MB, y en la bandeja no consume procesador.
- **Revisión de seguridad completa** (detalle más abajo).
- **Interfaz en español e inglés.**
- **Guardián de Kairo:** abre Kairo o apaga, reinicia o suspende la PC desde el móvil aunque Kairo esté cerrado.
- **Kairo para Linux y macOS** (como PC anfitriona, versión preliminar).
- **Buscador (Ctrl+K)** de conversaciones, acciones y ajustes, y **atajo global** para abrir Kairo desde cualquier programa (por defecto Ctrl+Alt+K, configurable).
- **Reglas «si pasa X, haz Y»**, tareas con aviso y modo concentración.
- **Animaciones** en toda la app (se pueden reducir).

## PC
- **Música:** lo que suena en Spotify o el navegador, con portada, controles y letra. Historial de lo que escuchaste.
- **Tu día en Inicio:** tiempo, estado de la PC, tareas que se marcan ahí mismo y notas. Se prepara solo y no gasta IA.
- **Tamaño de la app** del 70 % al 125 %, cinco tamaños de texto y alto contraste.
- **PIN** para abrir Kairo, con pantalla de bloqueo propia.
- **Más IAs gratuitas:** NVIDIA, Cohere, Z.ai, Cloudflare y Pollinations (sin clave).
- **Modo mini:** ventanita flotante con la hora, lo que viene y la música.
- **Comprobador real de Tailscale y móviles:** sin falsos positivos, con el detalle de cada móvil, su batería y el botón «Hacer sonar el móvil».
- **Portátil o sobremesa:** Kairo lo detecta y adapta brillo, batería y consejos.
- **Captura anotada:** captura la pantalla y dibuja encima con lápiz y rectángulos.
- **Cinco colores**, saludo con tu nombre, atajos de texto (/atajo) y tema automático según la hora.
- **Vigilancia:** avisos de internet caído, programas nuevos instalados o al inicio de Windows, dispositivos nuevos en tu red y nuevos móviles vinculados.
- **Salud:** descanso visual 20-20-20, postura, agua, hora de dormir y apagado nocturno (todo opcional).
- **No molestar** por horario y **modo presentación** automático.
- **Resumen semanal y diario**, informe de uso del PC y horas por proyecto.
- **Rutinas aprendidas:** Kairo te propone automatizar lo que repites.
- **Deshacer** la última acción, botón **Repetir** en el Registro y modo seguro si Kairo falla al arrancar.
- **Actualización automática** del programa en Windows, con las novedades y comprobación de la huella.
- **Versión portable** (archivo `portable.txt` junto a kairo.exe).

## Nuevas órdenes para la IA
Velocidad de internet y su historial, salud de los discos, archivos grandes y duplicados, buscar, comprimir y descomprimir,
ordenar Descargas, programas instalados, actualizar y desinstalar con winget, programas en marcha, puertos abiertos, PATH,
apagar el monitor, estado de un repositorio de GitHub, leer una web, dispositivos de tu Wi-Fi, programas al inicio,
limpiar la PC, comparar documentos, leer el texto de la pantalla, crear imágenes, citar páginas de un PDF,
exportar un chat a Markdown, tareas y agenda, temporizador de sueño, volumen por programa, micrófono, GPU y temperatura,
Bluetooth y resolución de pantalla. Las que cambian algo siempre piden confirmación.

## Móvil (Android)
- **Mosaicos** de ajustes rápidos (Bloquear PC, Detener todo, Encender PC, Hablar con Kairo, Música de la PC) y **atajos** al mantener el icono (también con Google Assistant).
- **Widgets** nuevos (1×1 y mando 4×1 con la canción que suena) y CPU/RAM en el widget principal.
- **Mando de presentaciones**, **escanear documentos a PDF**, **QR a la PC**, **foto a la PC**, **nota de voz**, captura de la PC e historial del portapapeles.
- **Encender la PC al llegar a casa** y **descargar en la PC** desde «Compartir».
- **Permisos por móvil:** acceso completo o limitado (solo música, volumen, presentaciones y bloquear).
- Avisos de la PC, alarma «busca mi móvil» y aviso de actualización del APK.

## Rendimiento
- Motor de dibujo elegido para gráficas integradas: unas 20 veces menos memoria de vídeo y mucho menos procesador al animar.
- El fondo y los paneles se dibujan una vez, no con cada cambio.
- Oculta en la bandeja o minimizada, Kairo deja de consultar y devuelve la memoria; el móvil sigue funcionando igual.
- Menos procesos de Windows en segundo plano.

## Seguridad
- Las actualizaciones solo salen de este repositorio: la dirección ya no es un ajuste, y sin huella SHA-256 correcta no se instala nada.
- Un móvil no puede hacerse pasar por la propia PC, aunque use su mismo nombre.
- Las páginas web abiertas en el navegador no pueden hablar con Kairo.
- La IA solo lee páginas de internet: nunca esta PC ni la red local, tampoco mediante redirecciones.
- Lo recibido del móvil o descargado lleva la marca «vino de internet» de Windows, y desde el móvil solo se abren documentos, imágenes, audio y vídeo.
- Los .zip con rutas tramposas o que se inflan sin fin no se descomprimen.
- El PIN espera cada vez más tras varios fallos, también si se reinicia Kairo.
- El Guardián protege su carpeta frente a otros usuarios de la PC y ya no se le puede bloquear desde la red.

## Correcciones
Crear conversaciones ya no falla, Kairo ya no se duplica en la barra de tareas, el menú de la bandeja no deja ventanas negras ni sale gigante,
el panel carga más rápido y sin mover los botones, la IA ya no hace acciones que nadie pidió y gasta muchos menos tokens, los chats borrados desaparecen en todos los dispositivos
y muchos otros arreglos de estabilidad.

## Instalar o actualizar
- **Windows 10/11:** descarga `Kairo-Setup-1.2.0.exe` y ejecútalo (se conservan tus datos). Si ya tienes Kairo 1.2.0 o superior, se actualiza solo desde Ajustes › Datos › Buscar actualizaciones.
- **Android 8+:** descarga `Kairo-1.2.0-android.apk` e instálalo encima de la versión anterior.
- **Linux y macOS:** los paquetes se generan solos en esta release (GitHub Actions).

## Huellas SHA-256
```
343b1cac10056924f3ddd48ade757264e781fccb85e204ed67da220db01a4eb5  Kairo-Setup-1.2.0.exe
69a8289c36e686fd8162734f6637d53a48da808fbd3f95ab81368f536e1cf7de  Kairo-1.2.0-android.apk
```
