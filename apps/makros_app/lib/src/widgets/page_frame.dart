import 'package:flutter/material.dart';

import '../theme.dart';
import 'tone.dart';

/// Écran : bulles de fond figées, bouton du menu, titre et contenu défilant.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.back = false,
    this.trailing,
    this.actionSpace = 96,
  });

  final String title;
  final List<Widget> children;

  /// Bouton principal, fixe en bas de l'écran.
  final Widget? action;

  /// Écran ouvert par-dessus : retour à la place du menu.
  final bool back;

  /// À droite du titre.
  final Widget? trailing;

  /// Place libre en bas, pour que [action] ne cache rien.
  final double actionSpace;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _content(context),
      if (action case final action?)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .22],
                colors: [Color(0x00F4F0E8), Palette.creme],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: SizedBox(width: double.infinity, child: action),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _content(BuildContext context) => CustomPaint(
    painter: const BubblesPainter(screenBubbles),
    child: SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          MediaQuery.textScalerOf(context).scale(actionSpace) +
              MediaQuery.paddingOf(context).bottom,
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
                      tooltip: back ? 'Retour' : 'Ouvrir le menu',
                      onPressed: () => back
                          ? Navigator.maybePop(context)
                          : Scaffold.of(context).openDrawer(),
                      icon: Icon(
                        back ? Icons.arrow_back_rounded : Icons.menu_rounded,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title, style: display(28)),
                      ),
                    ),
                    ?trailing,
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
