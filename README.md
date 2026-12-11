<p align="center"><img src="docs/kairo_icon.png" width="96" alt="Kairo"></p>

<h1 align="center">Kairo</h1>
<p align="center">Controla tu PC con lenguaje natural desde Windows y Android, usando solo IAs y servicios gratuitos.</p>

---

## Descargar
| Plataforma | Archivo |
|---|---|
| Windows 10/11 (64 bits) | [`Kairo-Setup-1.2.0.exe`](https://github.com/lucxifvr-dev/Kairo-Project/releases/latest) |
| Android 8+ (casi todos los móviles) | [`Kairo-1.2.0-android.apk`](https://github.com/lucxifvr-dev/Kairo-Project/releases/latest) |

Huellas SHA-256 para verificar la descarga:
```
343b1cac10056924f3ddd48ade757264e781fccb85e204ed67da220db01a4eb5  Kairo-Setup-1.2.0.exe
69a8289c36e686fd8162734f6637d53a48da808fbd3f95ab81368f536e1cf7de  Kairo-1.2.0-android.apk
```

**Requisitos:** PC con **Windows 10/11 (64 bits)** y móvil **Android 8+**. No hay versión para iPhone.

**Linux y macOS (anfitrión, versión preliminar):** cada release adjunta `kairo-…-linux-x64.tar.gz` (descomprime y ejecuta
`./instalar.sh`) y `Kairo-…-macos.dmg` (sin firma de Apple: la primera vez, clic derecho › Abrir). Los compila GitHub
Actions (`.github/workflows/escritorio.yml`). Funcionan el chat, las IAs, el móvil, archivos, volumen, música,
portapapeles, energía y bloqueo. Lo que depende de Windows (control de pantalla, touchpad, AnyDesk, Guardián, limpieza,
brillo y salidas de audio) no aparece en esos sistemas. En Linux conviene tener `playerctl`, `wl-clipboard` o `xclip`
y `pactl`.

**Primeros pasos**
1. Instala [Tailscale](https://tailscale.com/download) (gratis) en el PC y en el móvil con la misma cuenta.
2. Instala Kairo en el PC y sigue la bienvenida: pega una clave gratuita de IA (por ejemplo de
   [Google AI Studio](https://aistudio.google.com/apikey) o [Groq](https://console.groq.com/keys)) y genera el código QR.
3. Instala el APK en el móvil (permite «instalar apps desconocidas») y escanea el código.
4. Recomendado: en Tailscale › Settings activa **Run unattended** para que siga conectado aunque cierres su ventana.

**Guardián de Kairo** (opcional en el instalador): un servicio de Windows de unos 4 MB y 0 % de CPU que mantiene
Tailscale conectado y permite, desde el móvil, **abrir Kairo** o **apagar, reiniciar o suspender la PC aunque Kairo esté cerrado**.
Las órdenes van firmadas con una clave que solo conoce tu móvil vinculado, caducan a los 90 s y solo se aceptan desde
tu red local o Tailscale.

> **Descargas oficiales:** solo las de este repositorio y [lucxifvr-dev.github.io](https://lucxifvr-dev.github.io).
> Los APK oficiales van firmados con el certificado indicado en [TRADEMARKS.md](TRADEMARKS.md#descargas-oficiales).

Windows puede mostrar «Windows protegió su PC» porque el instalador no está firmado con un certificado de pago:
pulsa «Más información › Ejecutar de todas formas». Si prefieres no fiarte del binario, compílalo tú (abajo).

## Qué es
Kairo es una app nativa en **Flutter**. El PC con Windows es el **anfitrión**: ejecuta las acciones, guarda la memoria y habla
con las IAs. El móvil Android es el **mando**: chat, confirmaciones, notificaciones, voz y encendido remoto.

## Funciones
Novedades de esta versión: **[docs/ACTUALIZACION-1.2.0.md](docs/ACTUALIZACION-1.2.0.md)**.

- **Inicio** con lo que has hecho hoy, lo que viene y la caja para pedir algo; **Controles**, **Reglas** y **Ajustes** con buscador.
- Chat con una cadena de IAs gratuitas (Gemini, Groq, OpenRouter, Mistral, Cohere, NVIDIA… y Ollama local) con relevo automático,
  comprobación real de cada proveedor y elección según la tarea.
- Acciones en el PC con tres niveles fijos de seguridad: **libres**, **con confirmación** y **bloqueadas**.
  La IA nunca decide sus propios permisos.
- Control de pantalla (UI Automation + capturas de la ventana activa), lectura de Word/PDF (OCR de Windows),
  Spotify, audio, energía, notas, recordatorios, temporizadores, recetas y comandos con barra (`/ayuda`).
- Ligera: oculta en la bandeja no gasta procesador. Interfaz en español e inglés, temas oscuro y claro.
- Móvil: vinculación por QR, voz y manos libres, huella para aprobar, ver la pantalla del PC con touchpad,
  archivos y portapapeles, tres widgets, mosaicos de ajustes rápidos, atajos (también por Google Assistant),
  «Compartir con Kairo» (abrir o descargar enlaces en la PC) y modo sin PC.
- Avisos al móvil (desbloqueo de la PC, disco lleno, batería baja, CPU al máximo) y resumen semanal sin IA.
- Encendido remoto por Wake-on-LAN y puente opcional con una TV box Android.
- Privacidad: datos solo en el PC, ocultación de datos sensibles antes de enviar a una IA, chats de incógnito,
  copia cifrada con contraseña (AES-256-GCM) y conexión por Tailscale.

Más detalle en [`docs/CHANGELOG.md`](docs/CHANGELOG.md).

## Requisitos
- [Flutter](https://flutter.dev) estable (Dart 3.13 o superior).
- Windows 10/11 con Visual Studio Build Tools (C++ de escritorio) y `nuget` en el PATH.
- Android SDK (compileSdk 37) para el APK.
- [Tailscale](https://tailscale.com) (gratis) en el PC y el móvil para conectarlos de forma cifrada.

## Compilar
```bash
cd app
flutter pub get
flutter build windows --release
flutter build apk --release --target-platform android-arm,android-arm64
flutter build linux --release   # en Linux (paquetes: libgtk-3-dev libsecret-1-dev libayatana-appindicator3-dev)
flutter build macos --release   # en un Mac con Xcode
```
El Guardián se compila con el compilador de C# que ya trae Windows (no hay que instalar nada):
```powershell
cd guard
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /target:exe /out:KairoGuard.exe /r:System.ServiceProcess.dll KairoGuard.cs
```
El instalador de Windows se genera con [Inno Setup](https://jrsoftware.org/isinfo.php) a partir de `installer/kairo.iss`.

### Firmar el APK con tu propia clave
Las claves de firma **no** están en el repositorio. Crea la tuya y copia la plantilla:
```bash
keytool -genkeypair -keystore app/android/kairo-release.jks -alias kairo -keyalg RSA -keysize 4096 -validity 10000
cp app/android/key.properties.example app/android/key.properties   # y rellena las contraseñas
```
Sin `key.properties` el APK se firma con la clave de depuración.

## Claves de IA
Ninguna clave va en el código. Se introducen desde la app (Ajustes › IAs y límites) y se guardan cifradas en el
almacén seguro del sistema operativo. Todas las IAs de la cadena tienen capa gratuita sin tarjeta.

## Pruebas
```bash
cd app
flutter test                       # pruebas unitarias y de interfaz
dart run tool/security_probe.dart  # prueba de seguridad contra un anfitrión en marcha en este PC
```

## Estructura
```
app/lib/ai        proveedores de IA y cadena con relevo
app/lib/actions   herramientas del PC y política de permisos
app/lib/net       anfitrión, cliente, vinculación, puente, copias, Spotify
app/lib/chat      historial y memoria
app/lib/ui        interfaz (escritorio y móvil)
installer/        instalador de Windows (Inno Setup)
guard/            Guardián (servicio de Windows en C#)
docs/             novedades y registro de cambios
```

## Licencia y marca
El código se publica bajo la [Licencia Apache 2.0](LICENSE) © 2026 .lucxifvr_.
El nombre **Kairo**, el logotipo y el alias **.lucxifvr_** son marcas del autor y no forman parte de la licencia:
si publicas una versión modificada, cámbiale el nombre, el logo y la firma. Detalles en [TRADEMARKS.md](TRADEMARKS.md)
y [NOTICE](NOTICE).

