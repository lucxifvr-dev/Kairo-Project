import 'dart:io';
import 'package:flutter/material.dart';
import 'app.dart';
import 'guard.dart';
import '../net/host.dart' show hostHealth;
import 'i18n.dart';
import 'kit.dart';
import 'settings.dart' show PairDialog, askPin, openWeb;
import 'titlebar.dart';

/// Bienvenida en la PC: cuatro pasos cortos (IA, red privada, móvil y PIN). Todos se pueden dejar para luego.
class Onboarding extends StatefulWidget {
  const Onboarding(this.s, {super.key, required this.onDone, required this.onOpenAis});
  final Session s;
  final VoidCallback onDone, onOpenAis;
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int step = 0;
  bool busy = false;
  String msg = '';
  final key1 = TextEditingController();

  @override
  void dispose() {
    key1.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      await widget.s.client.call('settings_set', {'key': 'onboarded', 'value': true});
    } catch (_) {}
    widget.onDone();
  }

  void _next() {
    if (step == 3) {
      _finish();
    } else {
      setState(() {
        step++;
        msg = '';
      });
    }
  }

  /// Paso 1: guarda la clave de Gemini, la prueba y elige el mejor modelo.
  Future<void> _gemini() async {
    final ch = widget.s.host!.chain, v = key1.text.trim();
    if (v.isEmpty) return setState(() => msg = 'Pega la clave o pulsa «Lo haré luego»');
    setState(() {
      busy = true;
      msg = 'Probando la clave';
    });
    try {
      await ch.setKey('gemini', v);
      final r = await ch.autoPick('gemini', (_) {});
      if (!mounted) return;
      if (ch.states.value['gemini']?.status == 'Disponible') return _next();
      setState(() => msg = r);
    } catch (_) {
      if (mounted) setState(() => msg = 'Esa clave no funciona. Cópiala entera y prueba otra vez.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = K.of(context);
    final ready = widget.s.host!.chain.states.value.values.any((x) => x.status == 'Disponible');
    final (String t, String d, Widget? body, String ok, VoidCallback on) = switch (step) {
      0 => (
          'Conecta una IA gratis',
          'Saca una clave en Google AI Studio, sin tarjeta, y pégala aquí. Kairo hace el resto.',
          Column(children: [
            SizedBox(
              width: 400,
              height: 46,
              child: TextField(
                controller: key1,
                obscureText: true,
                style: ts(15, c: k.fg),
                decoration: InputDecoration(
                  hintText: tr('Clave de Gemini'),
                  hintStyle: ts(15, c: k.mute),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: k.accent)),
                ),
                onSubmitted: (_) => _gemini(),
              ),
            ),
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Btn('Abrir Google AI Studio', small: true, onTap: () => openWeb('aistudio.google.com/apikey')),
              const SizedBox(width: 8),
              Btn('Tengo otra IA', small: true, onTap: () async {
                await _finish();
                widget.onOpenAis();
              }),
            ]),
          ]),
          'Continuar',
          ready && key1.text.isEmpty ? _next : _gemini,
        ),
      1 => (
          'Une la PC y el móvil',
          'Tailscale, gratis, crea una red privada entre los dos que también funciona fuera de casa. Instálalo en ambos con la misma cuenta.',
          ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: hostHealth,
            builder: (_, h, __) => h['ts'] == 'ok'
                ? Row(mainAxisSize: MainAxisSize.min, children: [Dot(k.accent, pulse: true), const SizedBox(width: 10), KText('Tailscale ya funciona en esta PC', style: ts(15, c: k.fg))])
                : Btn('Descargar Tailscale', onTap: () => openWeb('tailscale.com/download')),
          ),
          'Continuar',
          _next,
        ),
      2 => (
          'Vincula tu móvil',
          'Instala Kairo en el móvil y escanea el código. Así controlas la PC desde cualquier sitio.',
          Btn('Mostrar el código', onTap: () async {
            final h = widget.s.host!, tk = h.newPairToken();
            if (tk == null) return toast(context, 'Kairo no está escuchando: reinícialo');
            await showDialog<void>(context: context, builder: (_) => PairDialog(widget.s, tk));
            h.pairExpiry.value = null;
          }),
          'Continuar',
          _next,
        ),
      _ => (
          'Ponle un PIN',
          'Si alguien más usa esta PC, Kairo pedirá tu PIN al abrirse. Lo delicado siempre te pregunta antes, con PIN o sin él.',
          ListenableBuilder(listenable: Guard.instance, builder: (_, __) => Guard.instance.hasPin ? KText('PIN guardado', style: ts(15, c: k.act)) : Btn('Elegir un PIN', onTap: () => askPin(context))),
          'Empezar',
          _finish,
        ),
    };
    return Stack(children: [
      const Positioned(left: 0, right: 0, top: 0, height: 60, child: KTitleBar()),
      if (Platform.isWindows) const Positioned(right: 0, top: 0, height: 60, child: KCaption()),
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 40),
          child: Column(children: [
            const Glass(radius: 26, width: 104, height: 104, child: Center(child: KLogo(88))),
            const SizedBox(height: 26),
            KSwitch(
              id: step,
              child: Column(children: [
                KText(t, textAlign: TextAlign.center, style: display(context, 30)),
                const SizedBox(height: 10),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 430), child: KText(d, textAlign: TextAlign.center, style: ts(16, c: k.ink2, h: 1.5))),
                const SizedBox(height: 26),
                ?body,
              ]),
            ),
            if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(tr(msg), style: ts(13.5, c: k.mute))),
            const SizedBox(height: 22),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (step < 3) ...[Btn(step == 0 ? 'Lo haré luego' : 'Ahora no', onTap: _next), const SizedBox(width: 10)],
              Btn(ok, kind: BtnKind.primary, busy: busy, onTap: on),
            ]),
            const SizedBox(height: 34),
            Semantics(
              label: 'Paso ${step + 1} de 4',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 4; i++)
                  GestureDetector(
                    onTap: () => setState(() => step = i),
                    child: Container(width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(color: i == step ? k.fg : k.q2, shape: BoxShape.circle)),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }
}
