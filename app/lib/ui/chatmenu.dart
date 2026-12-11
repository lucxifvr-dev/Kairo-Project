import 'package:flutter/material.dart';
import 'app.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';

/// Menú de un chat: fijar, renombrar, archivar, ver lo enviado a la IA y borrar.
Future<void> showChatMenu(BuildContext context, Session s, Map<String, dynamic> c, {Offset? at, VoidCallback? onDeleted}) async {
  final k = K.of(context);
  final pinned = c['pinned'] == true, archived = c['archived'] == true, inc = c['incognito'] == true;
  PopupMenuItem<String> item(String v, KIconData i, String t, {bool danger = false}) => PopupMenuItem(
        value: v,
        height: 38,
        child: Row(children: [
          KIcon(i, size: 17, color: danger ? k.bad : k.dim),
          const SizedBox(width: 10),
          Text(t, style: body(context, 13, col: danger ? k.bad : k.fg)),
        ]),
      );
  final items = <PopupMenuEntry<String>>[
    if (!inc) item('pin', KI.pin, pinned ? 'Quitar de fijados' : 'Fijar arriba'),
    if (!inc) item('rename', KI.pencil, 'Renombrar'),
    if (!inc) item('archive', KI.archive, archived ? 'Sacar del archivo' : 'Archivar'),
    item('sent', KI.eye, 'Ver qué se envió a la IA'),
    if (!inc) item('export', KI.download, 'Exportar a Markdown'),
    const PopupMenuDivider(height: 8),
    item('delete', KI.trash, 'Borrar', danger: true),
  ];
  final String? v;
  if (at != null) {
    // Con la app escalada, la posición del ratón se pasa a las coordenadas de la interfaz.
    final o = (Overlay.of(context).context.findRenderObject() as RenderBox).globalToLocal(at);
    final size = MediaQuery.sizeOf(context);
    v = await showMenu<String>(context: context, position: RelativeRect.fromLTRB(o.dx, o.dy, size.width - o.dx, size.height - o.dy), items: items);
  } else {
    v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: k.s1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: k.line2, borderRadius: BorderRadius.circular(2))),
          for (final e in items)
            if (e is PopupMenuItem<String>) InkWell(borderRadius: BorderRadius.circular(12), onTap: () => Navigator.pop(ctx, e.value), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12), child: e.child)) else const Divider(),
        ]),
      ),
    );
  }
  if (v == null || !context.mounted) return;
  final id = '${c['id']}';
  switch (v) {
    case 'pin':
      await s.meta(id, pinned: !pinned);
    case 'archive':
      await s.meta(id, archived: !archived);
      if (context.mounted) toast(context, archived ? 'Chat recuperado del archivo' : 'Chat archivado');
    case 'export':
      try {
        final r = await s.client.q('md_export', {'chatId': id});
        if (context.mounted) toast(context, 'Exportado en ${r['path']}');
      } catch (_) {
        if (context.mounted) toast(context, 'No se pudo exportar');
      }
    case 'rename':
      final ctl = TextEditingController(text: '${c['title']}');
      final t = await showDialog<String>(
        context: context,
        builder: (ctx) => KDialog(
          title: const KText('Renombrar chat'),
          content: SizedBox(width: 380, child: TextField(controller: ctl, autofocus: true, maxLength: 80, onSubmitted: (x) => Navigator.pop(ctx, x))),
          actions: [
            Btn('Cancelar', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx)),
            Btn('Guardar', kind: BtnKind.primary, onTap: () => Navigator.pop(ctx, ctl.text)),
          ],
        ),
      );
      ctl.dispose();
      if (t != null && t.trim().isNotEmpty) await s.meta(id, title: t.trim());
    case 'sent':
      String txt;
      try {
        txt = '${(await s.client.q('ai_last', {'chatId': id}))['text']}';
      } catch (_) {
        txt = 'No disponible (¿PC conectada?)';
      }
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => KDialog(
          title: const KText('Lo último que se envió a la IA'),
          content: SizedBox(
            width: 640,
            height: 420,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KText('Los datos sensibles (correos, teléfonos, tarjetas, IBAN) se ocultan antes de enviar si la opción está activa.', style: dim(ctx, 12)),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(15), border: Border.all(color: k.line)),
                  child: SingleChildScrollView(child: SelectableText(txt, style: mono(ctx, 11.5, col: k.fg))),
                ),
              ),
            ]),
          ),
          actions: [Btn('Cerrar', onTap: () => Navigator.pop(ctx))],
        ),
      );
    case 'delete':
      if (!await confirmDialog(context, 'Borrar chat', '«${c['title']}» se borrará. Los recuerdos no se tocan.', ok: 'Borrar', danger: true)) return;
      final ok = await s.deleteChat(id);
      if (!context.mounted) return;
      if (!ok) {
        toast(context, 'No se pudo borrar (¿está respondiendo?)');
      } else {
        onDeleted?.call();
      }
  }
}
