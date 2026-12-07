# KAIRO — GUÍA UI COMPACTA
Referencia de diseño consolidada · sustituye la consulta repetida de las 34 capturas

## 1. Identidad
- Nombre: Kairo. Marca: K geométrica con dos nodos conectados.
- Colores: tinta `#0F172A`, menta `#2DD4BF`, cielo `#38BDF8`, crema `#F6F3EC`, noche `#1A2540`.
- Tipografía: serif para títulos y respuestas de IA; sans-serif legible para controles.
- Minimalista, calmada y cálida, inspirada en la claridad de Claude, pero con identidad propia.
- Modos claro/oscuro y automático; idioma y escala de texto configurables.
- Esquinas redondeadas, espacio generoso, bordes/sombras discretos.
- Iconos minimalistas propios; no usar emojis como iconografía de interfaz.
- No mostrar logo ni nombre Kairo en la barra de título.
- Copyright exacto: `© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED` sin icono rojo.

## 2. Reglas de composición
- La caja de escritura permanece pegada al borde inferior en todos los chats, incluido chat nuevo.
- En escritorio, barra lateral y panel de registro pueden ocultarse/mostrarse desde controles con iconos en la barra de título; no poner marca en esa barra.
- Diseño adaptable: escritorio con navegación lateral y panel de registro opcional; Android con navegación compacta.
- Estados siempre visibles: PC conectada/apagada, control de PC activo/pausado, IA actual y estado de tarea.
- No comunicar éxito hasta que la operación esté verificada.
- Confirmaciones y bloqueos deben ser visualmente inequívocos; nunca confundir una acción propuesta con una acción ejecutada.

## 3. Componentes comunes
- Chat: burbujas/mensajes, streaming, adjuntos, voz, tarjetas de acciones, errores, cancelación y progreso.
- Composer inferior: adjuntar, texto, micrófono, enviar; estado de envío y permisos.
- Selector IA: proveedor activo, cambio automático, disponibilidad, consumo diario/mensual y límites estimados marcados como estimación.
- Tarjeta de acción: acción, alcance, nivel de riesgo, resultado esperado y estado real.
- Confirmación: resumen concreto, elementos afectados, consecuencias, permitir/rechazar; nunca aprobación ambigua.
- Ayuda: orden original, punto de atasco, intentos/errores, proveedores participantes y opciones para orientar, hacerlo manualmente o cancelar.
- Registro: hora, acción, nivel, resultado y detalle.
- Estado de conexión: PC en línea, sin conexión o apagada; reconexión y última actividad.

## 4. Pantallas Windows
1. Chat nuevo y chat activo.
2. Lista/búsqueda de conversaciones con fecha/hora secundaria al título.
3. Selector de IA y consumo.
4. Registro de acciones, ocultable.
5. Tarjeta de tarea pausada/ayuda.
6. Vinculación QR/token y dispositivos revocables.
7. Ajustes:
   - General: tema, idioma, tamaño, inicio con Windows, bandeja.
   - Personalización: instrucciones y estilo de respuesta.
   - IAs y límites: orden, claves, estado, presupuesto.
   - Memoria: recuerdos y recetas editables.
   - Seguridad: niveles, dispositivos, permisos y registro.
   - Control de pantalla: captura, ventana activa, contraseñas, apps sensibles.
   - Voz y notificaciones.
   - Encendido PC: WoL, cola y puente opcional.
   - Datos: exportar, buscar y borrar.
8. Estado anfitrión en bandeja del sistema y acción de pausar control remoto.

## 5. Pantallas Android
1. Bienvenida y vinculación por QR o token; explicar Tailscale.
2. Chat y chat nuevo con composer fijo inferior.
3. Lista y búsqueda de chats.
4. Confirmación de acción delicada.
5. Petición de ayuda y tarea pausada.
6. Selector de IA y consumo.
7. Adjuntar foto/archivo y dictado de voz.
8. PC apagada: modo preguntas, botón WoL y cola de tareas libres.
9. Ajustes equivalentes, adaptados a móvil.
10. Estado, registro y pausa de control remoto.

## 6. Estados que deben diseñarse
Vacío, cargando, streaming, enviando, conectado, reconectando, PC apagada, proveedor disponible/agotado/en espera/error, tarea en cola/en curso/verificando/pausada/completada/fallida/cancelada, confirmación pendiente/aprobada/rechazada, permiso denegado, adjunto inválido, micrófono denegado y copia pendiente/error.

## 7. Seguridad visual
- Diferenciar propuesta, solicitud de confirmación, ejecución y resultado.
- Mostrar exactamente qué archivo, aplicación, configuración o destino será afectado.
- Acciones bloqueadas no presentan botón de aprobación móvil.
- Avisar si la PC está bloqueada, UAC visible o aplicación sensible.
- El panel de registro debe poder ocultarse, pero el historial persistente no se desactiva por ocultarlo.
- Evitar mostrar secretos, tokens completos o claves.

## 8. Prototipo y aprobación
Antes de implementar la UI definitiva, crear prototipo navegable con datos simulados de todas las pantallas y estados importantes. El usuario revisa y aprueba explícitamente. Las capturas originales sirven como referencia visual, no como especificación rígida de cada píxel.
