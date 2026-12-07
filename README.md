<p align="center"><img src="docs/kairo_icon.png" width="96" alt="Kairo"></p>

<h1 align="center">Kairo</h1>
<p align="center">Controla tu PC con lenguaje natural desde Windows y Android, usando solo IAs y servicios gratuitos.</p>

---

## Descargar
| Plataforma | Archivo |
|---|---|
| Windows 10/11 (64 bits) | [`instaladores/Kairo-Setup-1.1.0.exe`](instaladores/Kairo-Setup-1.1.0.exe) |
| Android 8+ (casi todos los móviles) | [`instaladores/Kairo-1.1.0-android.apk`](instaladores/Kairo-1.1.0-android.apk) |

Huellas SHA-256 para verificar la descarga:
```
f64142f6c80241eb6612233cebb273f07514f36c1d1519feb37a2282d04e924b  Kairo-Setup-1.1.0.exe
76cc1a9bc43b9b4172f172b54e3bb6b735b059e1fdbf9bcc2378de9ba8b95692  Kairo-1.1.0-android.apk
```

**Primeros pasos**
1. Instala [Tailscale](https://tailscale.com/download) (gratis) en el PC y en el móvil con la misma cuenta.
2. Instala Kairo en el PC y sigue la bienvenida: pega una clave gratuita de IA (por ejemplo de
   [Google AI Studio](https://aistudio.google.com/apikey) o [Groq](https://console.groq.com/keys)) y genera el código QR.
3. Instala el APK en el móvil (permite «instalar apps desconocidas») y escanea el código.

> **Descargas oficiales:** solo las de este repositorio y [lucxifvr-dev.github.io](https://lucxifvr-dev.github.io).
> Los APK oficiales van firmados con el certificado indicado en [TRADEMARKS.md](TRADEMARKS.md#descargas-oficiales).

Windows puede mostrar «Windows protegió su PC» porque el instalador no está firmado con un certificado de pago:
pulsa «Más información › Ejecutar de todas formas». Si prefieres no fiarte del binario, compílalo tú (abajo).

## Qué es
Kairo es una app nativa en **Flutter**. El PC con Windows es el **anfitrión**: ejecuta las acciones, guarda la memoria y habla
con las IAs. El móvil Android es el **mando**: chat, confirmaciones, notificaciones, voz y encendido remoto.

## Funciones
- Chat con una cadena de IAs gratuitas (Gemini, Groq, OpenRouter, Mistral y Ollama local) con relevo automático,
  comprobación real de cada proveedor y elección según la tarea.
- Acciones en el PC con tres niveles fijos de seguridad: **libres**, **con confirmación** y **bloqueadas**.
  La IA nunca decide sus propios permisos.
- Control de pantalla (UI Automation + capturas de la ventana activa), lectura de Word/PDF (OCR de Windows),
  Spotify, audio, energía, notas, recordatorios, temporizadores, recetas y comandos con barra (`/ayuda`).
- Móvil: vinculación por QR, voz y manos libres, huella para aprobar, ver la pantalla del PC con touchpad,
  archivos y portapapeles, widget, «Compartir con Kairo» y modo sin PC.
- Encendido remoto por Wake-on-LAN y puente opcional con una TV box Android.
- Privacidad: datos solo en el PC, ocultación de datos sensibles antes de enviar a una IA, chats de incógnito,
  copia cifrada con contraseña (AES-256-GCM) y conexión por Tailscale.

Más detalle en [`docs/CHANGELOG.md`](docs/CHANGELOG.md) y en la documentación de diseño de [`docs/`](docs/).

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
flutter build apk --release --split-per-abi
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
docs/             diseño, decisiones y cambios
```

## Licencia y marca
El código se publica bajo la [Licencia Apache 2.0](LICENSE) © 2026 .lucxifvr_.
El nombre **Kairo**, el logotipo y el alias **.lucxifvr_** son marcas del autor y no forman parte de la licencia:
si publicas una versión modificada, cámbiale el nombre, el logo y la firma. Detalles en [TRADEMARKS.md](TRADEMARKS.md)
y [NOTICE](NOTICE).

