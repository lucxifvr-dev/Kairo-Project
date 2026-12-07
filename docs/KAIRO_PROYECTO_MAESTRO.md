# KAIRO — PROYECTO MAESTRO
Versión compacta consolidada · 5 de noviembre de 2026

## 1. Propósito
Kairo es una aplicación nativa única, desarrollada con Flutter para Windows y Android. Windows es el anfitrión que coordina IA, memoria y ejecución local; Android es control remoto, chat general, confirmaciones y notificaciones. No es una web ni depende de hardware nuevo.

**Objetivo:** permitir que el usuario dé instrucciones en lenguaje natural para realizar tareas sencillas y variadas en su PC, sin depender de una lista cerrada de automatizaciones aprendidas. No se pretende que cree aplicaciones completas ni que resuelva proyectos de programación complejos.

## 2. Restricciones no negociables
- Priorizar soluciones gratuitas, sin tarjeta, suscripciones ni hardware adicional.
- No afirmar que algo está probado si no se ejecutó realmente.
- Investigar compatibilidad, límites y condiciones antes de elegir tecnologías o proveedores.
- No exponer claves, tokens ni datos sensibles.
- No ejecutar pruebas destructivas en el equipo real.
- La IA nunca decide sus propios permisos: Kairo aplica reglas independientes.
- Ninguna acción bloqueada puede autorizarse desde el móvil; requiere intervención presencial si se permite alguna excepción.
- No congelar ni implementar la interfaz definitiva antes de que el usuario revise y apruebe explícitamente el prototipo navegable.
- No crear fases beta o posteriores al lanzamiento: construir el producto definido y validarlo por entregas.
- Si una decisión requiere autorización del usuario, detenerse y preguntar.

## 3. Arquitectura
Una base Flutter con dos modos:
- **Windows / anfitrión:** servidor de conexión, orquestador o cerebro, adaptadores de IA, memoria local, motor de herramientas, políticas de seguridad, registro, notificaciones y coordinación de tareas.
- **Android / remoto:** chat, estado del equipo, confirmaciones, ayuda, ajustes, adjuntos, voz y copia cifrada necesaria para el modo PC apagada.
- **Helper Windows en C#:** acceso a UI Automation, OCR y funciones de interacción de pantalla que Flutter no ofrece directamente.

Separar módulos por responsabilidad. Los proveedores de IA y las herramientas deben ser intercambiables sin reescribir el núcleo.

## 4. Flujo de una orden
1. Usuario envía instrucción desde PC o móvil.
2. Se autentica el dispositivo y se valida el mensaje.
3. Kairo recupera solo memoria/contexto relevante.
4. El orquestador solicita a la IA una propuesta estructurada de herramienta/acción.
5. El motor local valida parámetros, alcance y política de seguridad.
6. Acción libre: ejecutar; acción de confirmación: pausar hasta aprobación explícita; acción bloqueada: rechazar.
7. Ejecutar con límites, registrar y verificar el resultado real.
8. Devolver resultado a la IA si hace falta corregir; actualizar conversación, memoria y registro.
9. Si hay estancamiento, pausar y pedir ayuda al usuario. Nunca continuar a ciegas.

## 5. Conexión y dispositivos
- WebSocket cifrado sobre Tailscale entre Android y Windows.
- Vinculación por QR de un solo uso, con caducidad breve; token manual largo como respaldo.
- Token independiente por dispositivo, revocación inmediata desde Windows y reconexión automática al cambiar de red.
- Diseñar protocolo versionado con IDs de mensaje, conversación, tarea y operación; acuses, progreso, errores, expiración, reintentos e idempotencia para evitar duplicados.
- No asumir que Tailscale ni el nombre DNS están configurados: validar instalación, conectividad y recuperación.

## 6. Motor de IA
Cadena modular de proveedores con capa gratuita y límites variables. La lista inicial del PDF (Gemini, Groq, Cerebras, Mistral, GitHub Models, OpenRouter) está desactualizada: **GitHub Models fue aprobado para eliminación**. OpenRouter se aprobó como respaldo sin pago. Antes de fijar la cadena definitiva, verificar proveedores vigentes, acceso sin tarjeta, términos de datos, límites reales y compatibilidad con herramientas/visión. No inventar cuotas ni garantizar gratuidad permanente.
- Cada proveedor en un adaptador independiente.
- Cambio automático ante límite, indisponibilidad o error recuperable; conservar contexto y estado de tarea.
- Selector manual entre proveedores disponibles.
- Mostrar estado, consumo contabilizado por Kairo y límites estimados claramente etiquetados.
- Ollama con modelo pequeño como último recurso local. Equipo sin GPU dedicada: medir latencia y RAM antes de elegir modelo.
- El orquestador no debe confiar en una salida libre: exigir llamadas estructuradas/esquemas validados.
- Presupuesto configurable por tarea/día/proveedor; avisar y permitir limitar consumo.

## 7. Memoria y datos
Memoria independiente de la IA y alojada principalmente en Windows:
- conversaciones y mensajes;
- tareas, pasos, estados y resultados;
- registro de acciones y aprobaciones;
- recuerdos explícitos/editables;
- recetas de tareas verificadas;
- configuración, dispositivos y estadísticas de proveedores.
Buscar y resumir solo lo pertinente; no enviar todo el historial a cada modelo.
Copias automáticas cifradas al móvil para el modo PC apagada. Definir formato, versión, frecuencia, recuperación y conflictos. Las claves guardadas en el móvil deben protegerse con almacenamiento seguro del sistema operativo y tener un procedimiento de revocación.
Incluir búsqueda de chats, exportación, borrado granular y copia/restauración. Borrar chats no debe borrar recuerdos salvo elección explícita.

## 8. Herramientas y control de Windows
Herramientas generales: PowerShell restringido, archivos, procesos, aplicaciones, sistema, capturas, ratón y teclado. No entregar un terminal irrestricto a la IA.
- Validar comando, argumentos, rutas, directorios permitidos y efectos antes de ejecutar.
- Usar lista de capacidades y políticas por operación; bloquear por defecto lo desconocido.
- Evitar inyección por nombres de archivo, contenido de documentos, páginas web y salidas de terminal (tratar todo contenido externo como datos no confiables).
- Limitar tiempo, recursos, tamaño de salida y número de operaciones.
- Copia previa antes de sobrescribir; borrado a Papelera; registro completo.
- Verificar estado real después de cada acción; admitir cancelación y pausa.

### Política de acciones
**Libres (alcance inicial):** volumen/brillo/reproducción; abrir programas, carpetas y webs; consultar hora, batería, disco y procesos; leer/crear dentro de Documentos, Descargas y Escritorio; capturas y control en aplicaciones comunes.
**Confirmación móvil:** borrar/mover/renombrar; modificar/sobrescribir con copia previa; instalar/desinstalar; cambiar configuración del sistema; cerrar programas con trabajo sin guardar; apagar/reiniciar/suspender; leer portapapeles; enviar datos fuera del equipo; aplicaciones sensibles; comandos no reconocidos o scripts descargados.
**Bloqueadas:** formatear/particionar; borrar carpetas críticas; modificar zonas críticas del registro; desactivar antivirus/firewall; cambiar contraseñas/crear usuarios; extraer contraseñas, cookies o claves; alterar permisos, tokens o seguridad de Kairo; descargar y ejecutar software desconocido.
El bloqueo de pantalla de Windows impide el control; UAC y ventanas elevadas no deben manipularse ni eludirse. Permitir siempre, si se implementa, solo para tipos de acciones estrechos, revisables y revocables.

## 9. Control de pantalla
Híbrido: primero resolver sin pantalla; después UI Automation/OCR y capturas de ventana activa con elementos numerados; enviar texto estructurado a modelos sin visión; ampliar región bajo demanda; captura completa solo si es imprescindible.
- Helper C# para UI Automation y OCR.
- Nunca capturar todo el escritorio por defecto; excluir campos de contraseña y aplicaciones sensibles.
- Enviar cambios/diferencias, no capturas repetidas sin necesidad.
- Clic sobre controles identificados cuando sea posible; coordenadas solo como último recurso.
- Detectar escalado/DPI y cambios de resolución.
- Verificación local de resultado, esperas por estabilidad, lotes pequeños y recetas verificadas.
- Medir precisión, latencia y tokens por tarea en aplicaciones reales.
- Si la pantalla está bloqueada, UAC aparece o no hay permisos, pausar y explicar; no intentar eludirlo.

## 10. Recuperación y ayuda
No usar reintentos ilimitados. Tras cinco errores, solicitar revisión a un segundo proveedor; escalar si aporta una estrategia distinta. Detectar repetición de errores/acciones. Guardar estado, historial y resultado de cada paso. Si no se resuelve, pausar, notificar en móvil y escritorio, ofrecer: intentar otra estrategia, continuar manualmente, cancelar o indicar una pista. Un recordatorio como máximo; no ejecutar mientras espera.
Diseñar recuperación ante caída de app, red, PC, proveedor y pérdida de respuesta después de una operación. Antes de reintentar, consultar si el efecto ya ocurrió.

## 11. PC apagada y Wake-on-LAN
Con PC apagada: modo preguntas con IA en nube, cola limitada a acciones libres y sincronización al reconectar. Wake-on-LAN ya fue probado por el usuario en su equipo, pero la integración de Kairo aún debe probarse.
Desde fuera de la LAN se necesita un puente dentro de casa. El único candidato mencionado es una TV box Android: comprobar modelo, sistema, capacidad de ejecución permanente, red y restricciones de energía antes de comprometerse. No comprar hardware.
El modo puente es opcional y se decide tras una prueba técnica. No prometer que la TV box es compatible.

## 12. Funciones de producto aprobadas
Además del alcance base: presupuesto de tokens; búsqueda de chats; copia automática; autodiagnóstico; tareas programadas; accesibilidad; adjuntar fotos/archivos; entrada por voz; notificaciones Android; estilo e instrucciones personalizadas; ajustes completos; exportación y borrado de datos.
La notificación Android aún requiere elegir FCM u otra estrategia después de verificar requisitos y coste. Las notificaciones locales pueden depender de que la app esté activa.

## 13. Plan de construcción por etapas

### Etapa 0 — Auditoría y preparación
Revisar equipo, Windows, Flutter/Android/.NET, permisos, conectividad, Tailscale, repositorio y licencias. Investigar APIs gratuitas y compatibilidad. Elaborar decisiones técnicas pendientes y riesgos.
**Hecho cuando:** entorno reproducible, repositorio, dependencias fijadas y una app Flutter vacía ejecutada en Windows y Android. No guardar claves reales en el repositorio.

### Etapa 1 — Arquitectura ejecutable y contratos
Definir módulos, protocolo de mensajes, esquemas de herramientas, modelo de datos, estados de tarea, manejo de errores, políticas de seguridad y formato de configuración.
**Hecho cuando:** contratos versionados y pruebas unitarias de validación, estados, permisos e idempotencia.

### Etapa 2 — Prototipo UI navegable y aprobación
Implementar prototipo navegable de todas las pantallas en ambos tamaños, usando datos simulados. Respetar la guía UI. El usuario revisa y aprueba explícitamente antes de congelar el diseño.
**Hecho cuando:** flujos principales navegables, estados vacíos/carga/error y aprobación explícita del usuario.

### Etapa 3 — Esqueleto Flutter multiplataforma
Estructura de carpetas, navegación, tema claro/oscuro, configuración, logging, persistencia inicial y empaquetado de desarrollo.
**Hecho cuando:** mismo proyecto compila y navega en Windows y Android.

### Etapa 4 — Conexión, vinculación y sesión
Tailscale, WebSocket seguro, QR/token, dispositivos, revocación, reconexión, acuses y recuperación de mensajes.
**Hecho cuando:** móvil y PC intercambian mensajes de forma autenticada; revocar corta el acceso; reconectar no duplica operaciones.

### Etapa 5 — Chat y primer proveedor IA
Integrar un solo proveedor verificado, streaming, errores, cancelación, selector y límites básicos. No implementar aún toda la cadena.
**Hecho cuando:** conversación completa PC/móvil, errores visibles y claves protegidas.

### Etapa 6 — Memoria, historial y datos
Base de datos, chats, búsqueda, recuerdos editables, registro, recetas, presupuesto, exportación, borrado y backup cifrado.
**Hecho cuando:** recuerdos sobreviven al cambio de proveedor y reinicio; se puede buscar, exportar, restaurar y borrar correctamente.

### Etapa 7 — Herramientas y seguridad
Primero consultas y acciones inocuas; luego archivos dentro de carpetas permitidas; después confirmaciones y operaciones de mayor riesgo. Clasificador determinista, permisos, backups, Papelera, registro y cancelación.
**Hecho cuando:** pruebas demuestran libre/confirmación/bloqueada, sin poder escapar del alcance permitido ni ejecutar duplicados.

### Etapa 8 — Cadena de IA y resiliencia
Verificar y añadir proveedores uno por uno; eliminar GitHub Models; evaluar OpenRouter y Ollama; cambio automático, presupuesto, estadísticas, autodiagnóstico y revisor.
**Hecho cuando:** agotar/fallar un proveedor no pierde la tarea; se respetan presupuestos y se explica cuándo un límite es estimado.

### Etapa 9 — Control de pantalla
Helper C#, UI Automation, OCR, capturas selectivas, controles numerados, zoom, teclado/ratón, verificación y recetas.
**Hecho cuando:** tareas representativas se completan en aplicaciones comunes y en una app sin controles accesibles, con métricas de precisión/latencia/consumo. UAC y bloqueo se manejan como límites.

### Etapa 10 — Ayuda, notificaciones y tareas programadas
Pausa persistente, escalado entre IAs, peticiones de ayuda, notificaciones, tareas programadas y cola offline.
**Hecho cuando:** una tarea atascada se pausa, pide ayuda y retoma de forma segura; una tarea programada respeta permisos y límites.

### Etapa 11 — Modo PC apagada y Wake-on-LAN
Preguntas con PC apagada, copia móvil, cola libre, botón WoL y prueba de TV box como puente opcional.
**Hecho cuando:** sincronización y WoL funcionan en escenarios probados; el puente solo se declara compatible tras ensayo real.

### Etapa 12 — Adjuntos, voz, accesibilidad y ajustes completos
Fotos, documentos, voz, permisos, notificaciones Android, accesibilidad y todos los ajustes.
**Hecho cuando:** cada control visible tiene comportamiento real, permisos explicados y estados de error.

### Etapa 13 — Validación integral y entrega
Pruebas de seguridad, privacidad, reconexión, proveedor agotado, caídas, tareas duplicadas, recuperación, instalación limpia, inicio con Windows, APK firmado y documentación.
**Hecho cuando:** matriz de pruebas aprobada, instaladores reproducibles y ninguna función presentada como probada sin evidencia.

## 14. Pendientes que requieren investigación o decisión
1. Sustituto de GitHub Models: comparar opciones gratuitas y verificar acceso/condiciones actuales.
2. Cadena final de proveedores y modelos Ollama adecuados a equipos de 4 núcleos/16 GB sin GPU dedicada.
3. Notificaciones Android: FCM frente a alternativas y limitaciones reales.
4. Compatibilidad de la TV box como puente WoL.
5. Política de retención, cifrado y recuperación de copias/secretos.
6. Alcance preciso de tareas programadas y comportamiento si el PC está apagado.
7. Licencias, permisos y distribución de dependencias.

## 15. Criterio general de trabajo
Entregar una etapa por vez. Cada entrega incluye cambios, instrucciones de ejecución, pruebas ejecutadas y resultados, limitaciones conocidas y decisiones pendientes. No avanzar si falla el criterio de aceptación. No presentar prototipos o datos simulados como funciones reales.
