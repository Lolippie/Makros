import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_storage.dart';
import '../data/providers.dart';
import '../theme.dart';
import '../widgets/logo.dart';
import '../widgets/tone.dart';
import 'account.dart';
import 'email_screens.dart';
import 'form_page.dart';
import 'google_logo.dart';
import 'policy_sheet.dart';

const _background = [
  Bubble(1, .62, 120, Color(0x2B8FAF8A)),
  Bubble(0, 1, 150, Color(0x5524382C)),
];

/// Premier écran, puis « Se connecter » dans le menu. Le compte reste
/// facultatif.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen>
    with AccountAction {
  void _google() => submit(() async {
    if (!await askPrivacyPolicy(context, ref)) return;
    if (await gateway.signInWithGoogle()) await finish();
  });

  void _withoutAccount() => submit(() async {
    final navigator = Navigator.of(context);
    final owner = ref.read(ownerProvider);
    if (owner.status == OwnerStatus.undecided) {
      await ref
          .read(ownerProvider.notifier)
          .save(Owner(owner.id, OwnerStatus.local));
    }
    if (navigator.canPop()) navigator.pop();
  });

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Palette.foret,
      body: CustomPaint(
        painter: const BubblesPainter(_background),
        child: OnTone(
          tone: CardTone.foret,
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    const Expanded(
                      child: SizedBox(
                        width: double.infinity,
                        height: 200,
                        child: CustomPaint(painter: _LogoDecor()),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: _content(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('Makros', style: display(64, tracking: -.045, height: 1)),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'Retrouve tes repas et tes séances, même si tu changes de téléphone.',
        style: body(17),
      ),
      const SizedBox(height: 24),
      if (alert != null) ...[AccountAlert(alert!), const SizedBox(height: 16)],
      if (gateway.googleAvailable) ...[
        OutlinedButton.icon(
          onPressed: busy ? null : _google,
          // Couleurs imposées par Google pour son bouton.
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F1F1F),
            side: const BorderSide(color: Color(0xFF747775)),
          ),
          icon: const GoogleLogo(),
          label: Text(busy ? 'Connexion…' : 'Continuer avec Google'),
        ),
        const SizedBox(height: 10),
      ],
      if (ref.watch(emailSignInProvider))
        FilledButton.icon(
          onPressed: busy
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
                ),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            backgroundColor: Palette.creme,
            foregroundColor: Palette.encre,
            disabledBackgroundColor: Palette.creme.withValues(alpha: .5),
          ),
          icon: const Icon(Icons.mail_outline_rounded, size: 20),
          label: const Text('Continuer avec un e-mail'),
        ),
      const SizedBox(height: 8),
      LinkButton(
        label: 'Continuer sans compte',
        color: Palette.creme,
        onPressed: busy ? null : _withoutAccount,
      ),
      Text(
        'Tes données restent alors sur ce téléphone.',
        style: body(13),
        textAlign: TextAlign.center,
      ),
    ],
  );
}

/// Logo cerclé de crème et ses bulles, réduits si la place manque.
class _LogoDecor extends CustomPainter {
  const _LogoDecor();

  // Cadre du dessin de la maquette.
  static const _width = 334.0;
  static const _height = 344.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(size.width / _width, size.height / _height);
    canvas
      ..translate((size.width - _width * scale) / 2, 0)
      ..scale(scale)
      ..drawCircle(
        const Offset(300, 40),
        110,
        Paint()..color = const Color(0x338FAF8A),
      )
      ..drawCircle(
        const Offset(52, 306),
        21,
        Paint()
          ..color = const Color(0x8CBDA7E3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9,
      );
    const center = Offset(_width / 2, 196);
    canvas.drawCircle(center, 101, Paint()..color = Palette.creme);
    paintLogo(canvas, center, 92);
  }

  @override
  bool shouldRepaint(_LogoDecor old) => false;
}
