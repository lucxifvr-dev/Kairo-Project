# KAIRO — CONTEXTO TÉCNICO Y DECISIONES
Ficha breve para evitar releer conversaciones antiguas

## Equipo anfitrión de referencia
- Windows 10/11 de escritorio sin GPU dedicada (Kairo está pensado para equipos modestos).
- Wake-on-LAN se activa en la BIOS/UEFI del equipo (opción tipo «Wake on LAN» o «Power on by PCI-E»).
- Sin hardware adicional. Puente opcional: una TV box Android que se quede en la red de casa.
- Nunca se guardan datos de red ni MAC en documentos o prompts.

## Decisiones aprobadas
- Nombre Kairo; Flutter nativo Windows + Android; PC de escritorio como host.
- Un solo proyecto/base Flutter, con helper C# para UI Automation/OCR.
- Tailscale + WebSocket, QR de un uso y token de respaldo; sin Google Sign-In.
- Cadena de APIs gratuitas más Ollama local como último recurso.
- OpenRouter aprobado como respaldo sin pago.
- GitHub Models: eliminar; sustituto aún no seleccionado y debe investigarse.
- Memoria propia persistente, no ligada a un proveedor; copia cifrada en móvil.
- Acciones libres / confirmación móvil / bloqueadas; seguridad decidida por Kairo, no por IA.
- Bloquear pantalla requiere confirmación.
- Notificaciones Android aprobadas; mecanismo concreto pendiente.
- Funciones aprobadas: presupuesto de tokens, búsqueda de chats, copia automática, autodiagnóstico, tareas programadas y accesibilidad.
- Adjuntos, voz, ajustes completos, exportación/borrado.
- La app debe funcionar sin hardware adicional y priorizar opciones gratuitas.

## Decisiones de interfaz posteriores
- Barra de escritura siempre pegada abajo.
- Ocultar/mostrar barra lateral y panel de registro mediante iconos en la barra de título.
- Sin logo ni nombre Kairo en la barra de título.
- Iconos minimalistas propios, sin emojis.
- Copyright exacto: `© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED`, sin icono rojo.

## Reglas de colaboración
- Investigar antes de decidir; comprobar documentación y condiciones actuales.
- Diferenciar claramente: probado, implementado, supuesto y pendiente.
- No exponer claves, tokens, MAC ni datos privados.
- No realizar pruebas destructivas en el equipo real.
- No implementar/congelar UI final sin aprobación explícita del prototipo navegable.
- No inventar compatibilidad, cuotas gratuitas ni resultados de pruebas.
- Detenerse y preguntar cuando una decisión requiera autorización.
- Entregar cambios por etapa con comandos, pruebas, resultados y limitaciones.

## Advertencias para modelos de IA
- Leer primero `KAIRO_PROYECTO_MAESTRO.md`.
- Consultar `KAIRO_UI.md` solo al trabajar en interfaz.
- Consultar esta ficha para equipo, decisiones y restricciones.
- No regenerar ni resumir el documento completo en cada turno: conservar estos archivos como fuente de verdad.
- No asumir que una cuota de proveedor sigue vigente; verificar antes de integrarlo.
