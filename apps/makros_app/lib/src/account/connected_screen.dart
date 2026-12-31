import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/logo.dart';

class ConnectedScreen extends StatelessWidget {
  const ConnectedScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    // Icônes d'état sombres sur le fond crème.
    body: AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: LogoDisc(size: 128)),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      'Tu es connecté',
                      style: display(36),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Tes repas et tes plats de ce téléphone sont rattachés à ton '
                    'compte.',
                    style: body(16),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Voir ma journée'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
