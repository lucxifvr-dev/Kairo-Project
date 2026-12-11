# Marca y uso del nombre

El **código** de Kairo es libre bajo la [Licencia Apache 2.0](LICENSE): puedes usarlo, estudiarlo,
modificarlo y redistribuirlo respetando sus condiciones.

La **marca** no lo es. Son del autor (.lucxifvr_) y **no** se incluyen en la licencia:

- el nombre **Kairo** aplicado a esta aplicación;
- el logotipo de la **estrella de cuatro puntas con una órbita** y sus variantes (iconos de la app, del instalador y de la bandeja);
- el alias **.lucxifvr_**, su icono y la firma «hecho por .lucxifvr_».

## Lo que puedes hacer
- Usar, modificar y compartir el código según la licencia.
- Decir que tu proyecto está «basado en Kairo» o «es un fork de Kairo», con enlace a este repositorio.
- Compilar Kairo para tu uso personal sin cambiar nada.

## Lo que no puedes hacer sin permiso
- Publicar una versión modificada con el nombre **Kairo**, el logo o la firma del autor.
- Presentar una copia como oficial, como una actualización de Kairo o como obra del autor.
- Usar la marca para vender, cobrar o promocionar otros productos o servicios.

Si publicas un fork, **cambia el nombre, el logo, el identificador de la app** (`applicationId` en
`app/android/app/build.gradle.kts`) y **fírmalo con tu propia clave**.

## Descargas oficiales
Las únicas versiones oficiales son las publicadas en este repositorio y en
[lucxifvr-dev.github.io](https://lucxifvr-dev.github.io). Los APK oficiales están firmados con el certificado:

```
SHA-256: 8A:25:75:40:21:DA:DC:6B:82:42:B3:D4:7E:92:EB:EE:29:40:49:BD:C9:7F:51:99:95:A7:13:B3:C9:83:3E:80
```

Android no permite instalar encima de la app oficial una copia firmada por otra persona.
Puedes comprobar la firma con `apksigner verify --print-certs Kairo-*.apk`.

Para dudas sobre el uso de la marca, contacta con el autor a través de su web.
