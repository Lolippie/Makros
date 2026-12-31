import 'package:flutter/material.dart';

import '../theme.dart';
import 'tone.dart';

/// Écran : bulles de fond figées, bouton du menu, titre et contenu défilant.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const BubblesPainter(screenBubbles),
    child: SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          96 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Ouvrir le menu',
                      onPressed: () => Scaffold.of(context).openDrawer(),
                      icon: const Icon(Icons.menu_rounded),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title, style: display(28)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Affiché pendant le chargement ou en cas d'erreur de lecture.
class LoadState extends StatelessWidget {
  const LoadState({super.key, required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: failed
        ? Column(
            children: [
              const Text('Impossible de lire tes données.'),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Réessayer'),
              ),
            ],
          )
        : const Center(child: CircularProgressIndicator()),
  );
}
