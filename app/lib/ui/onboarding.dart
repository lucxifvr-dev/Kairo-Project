import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../ai/chain.dart';
import 'app.dart';
import 'i18n.dart';
import 'icons.dart';
import 'kit.dart';
import 'settings_extra.dart';

/// Bienvenida al primer arranque en la PC: 5 pasos cortos.
class Onboarding extends StatefulWidget {
  const Onboarding(this.s, {super.key, required this.onDone, required this.onOpenAis});
  final Session s;
  final VoidCallback onDone, onOpenAis;
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int step = 0;
  String? token;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      await widget.s.client.call('settings_set', {'key': 'onboarded', 'value': true});
    } catch (_) {}
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final h = widget.s.host!;
    final pages = <(String, String, Widget)>[
      (
        'Bienvenido a Kairo',
        'Tu PC, a una orden de distancia. Escribe o habla con Kairo desde la PC o el móvil y él hará las tareas por ti, usando solo IAs y servicios gratuitos.',
        const Column(children: [KLogo(84, tile: true), SizedBox(height: 18), Signature(size: 12)]),
      ),
      (
        'Conecta una IA gratuita',
        'Pega una clave gratuita (sin tarjeta) de Gemini, Groq u OpenRouter. Kairo la prueba de verdad y elige el mejor modelo.',
        ValueListenableBuilder<Map<String, ProviderState>>(
          valueListenable: h.chain.states,
          builder: (_, st, __) => Column(children: [
            for (final c in h.chain.cfgs.value)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Dot(st[c.id]?.status == 'Disponible' ? k.green : (st[c.id]?.status == 'Sin configurar' ? k.mute : k.amber)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(c.name, style: body(context, 13.5, w: FontWeight.w600))),
                  Text(st[c.id]?.status ?? '', style: mono(context, 11, col: k.dim)),
                ]),
              ),
            const SizedBox(height: 10),
            Btn('Configurar las IAs', icon: KI.sparkle, kind: BtnKind.primary, onTap: () async {
              await _finish();
              widget.onOpenAis();
            }),
          ]),
        ),
      ),
      (
        'Red privada con Tailscale',
        'Tailscale (gratis) une tu PC y tu móvil con una red cifrada, también fuera de casa. Instálalo en ambos con la misma cuenta.',
        ValueListenableBuilder<String>(
          valueListenable: h.bindInfo,
          builder: (_, b, __) => Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Dot(b.contains('(Tailscale)') ? k.green : k.amber),
              const SizedBox(width: 10),
              Text(b.contains('(Tailscale)') ? 'Tailscale detectado ✓' : 'Tailscale no detectado', style: body(context, 14, w: FontWeight.w600)),
            ]),
            const SizedBox(height: 12),
            if (!b.contains('(Tailscale)'))
              Btn('Descargar Tailscale', icon: KI.download, onTap: () => Process.run('rundll32', ['url.dll,FileProtocolHandler', 'https://tailscale.com/download/windows'])),
          ]),
        ),
      ),
      (
        'Vincula tu móvil',
        'Instala Kairo en Android y escanea este código. Sirve una sola vez y caduca en 5 minutos.',
        token == null
            ? Btn('Generar código', icon: KI.qr, kind: BtnKind.primary, onTap: () {
                final t = h.newPairToken();
                if (t == null) return toast(context, 'El anfitrión no está escuchando');
                setState(() => token = t);
              })
            : Column(children: [
                Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.all(10), child: QrImageView(data: token!, size: 170)),
                const SizedBox(height: 8),
                SelectableText(token!, style: mono(context, 11.5, col: k.fg)),
              ]),
      ),
      (
        'Seguridad',
        'Las acciones delicadas siempre piden confirmación y lo peligroso está bloqueado. Puedes poner un PIN a Kairo en esta PC.',
        const GuardSection(),
      ),
    ];
    final p = pages[step];
    return Scaffold(
      body: BrandGlow(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  for (var i = 0; i < pages.length; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(color: i <= step ? k.accent : k.line2, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                ]),
                const SizedBox(height: 26),
                KText('// paso ${step + 1} de ${pages.length}', style: mono(context, 12, col: k.accent)),
                const SizedBox(height: 8),
                Appear(key: ValueKey(step), child: Text(tr(p.$1), style: display(context, 30))),
                const SizedBox(height: 10),
                Text(tr(p.$2), style: dim(context, 14.5)),
                const SizedBox(height: 26),
                Appear(key: ValueKey('b$step'), child: Center(child: p.$3)),
                const SizedBox(height: 30),
                Row(children: [
                  TextButton(onPressed: _finish, child: KText('Saltar', style: body(context, 13, col: k.mute))),
                  const Spacer(),
                  if (step > 0) ...[Btn('Atrás', kind: BtnKind.ghost, onTap: () => setState(() => step--)), const SizedBox(width: 8)],
                  Btn(step == pages.length - 1 ? 'Empezar' : 'Siguiente', kind: BtnKind.primary, icon: step == pages.length - 1 ? KI.check : KI.chevronRight,
                      onTap: () => step == pages.length - 1 ? _finish() : setState(() => step++)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
