import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/providers.dart';
import '../theme.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'account.dart';

/// Demande l'accord sur la politique s'il manque. Vrai s'il est donné.
Future<bool> askPrivacyPolicy(BuildContext context, WidgetRef ref) async {
  final consents = ref.read(consentServiceProvider);
  final userId = ref.read(userIdProvider);
  if (!await consents.needsPrivacyPolicy(userId)) return true;
  if (!context.mounted) return false;
  final accepted = await openSheet<bool>(context, const _PolicySheet());
  if (accepted != true) return false;
  await consents.acceptPrivacyPolicy(userId);
  return true;
}

class _PolicySheet extends StatefulWidget {
  const _PolicySheet();

  @override
  State<_PolicySheet> createState() => _PolicySheetState();
}

class _PolicySheetState extends State<_PolicySheet> {
  static const _points = [
    (
      CardTone.lilas,
      'Ton suivi',
      'Repas, plats, poids, mensurations et séances.',
    ),
    (
      CardTone.lavande,
      'Ton profil',
      'Adresse e-mail, âge, taille et objectifs.',
    ),
    (
      CardTone.sauge,
      'Tes droits',
      'Une copie ou la suppression de tes données, en écrivant à '
          'support@makros.me.',
    ),
  ];

  bool _failed = false;

  Future<void> _read(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Aucun navigateur : dit ci-dessous, avec l'adresse.
    }
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final url = privacyPolicyUrl;
    return SheetFrame(
      title: 'Avant de te connecter',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Défile avec le reste : la place manque en gros caractères.
            const Text('Avec un compte, Makros garde en ligne :'),
            const SizedBox(height: 14),
            for (final (tone, title, text) in _points) ...[
              ToneCard(
                tone: tone,
                radius: 18,
                bubbles: false,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: body(15, weight: 700)),
                    Text(text),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (url != null)
              LinkButton(
                label: 'Lire la politique de confidentialité',
                onPressed: () => _read(url),
              ),
            if (_failed)
              Text(
                'Impossible d’ouvrir la page. Son adresse : $url',
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Refuser'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Accepter'),
        ),
      ],
    );
  }
}

/// Action secondaire, en texte souligné.
class LinkButton extends StatelessWidget {
  const LinkButton({
    super.key,
    required this.label,
    this.onPressed,
    this.color = Palette.encre,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 48),
      foregroundColor: color,
      disabledForegroundColor: color,
      textStyle: body(15, weight: 700).copyWith(
        decoration: onPressed == null
            ? TextDecoration.none
            : TextDecoration.underline,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}
