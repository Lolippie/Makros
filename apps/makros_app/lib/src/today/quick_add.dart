import 'package:flutter/material.dart';

import '../theme.dart';

enum QuickChoice {
  scan('Scanner', 'Scanner un produit', Icons.qr_code_scanner_rounded),
  food('Aliment', 'Ajouter un aliment', Icons.local_dining_rounded),
  dish('Plat', 'Ajouter un plat', Icons.ramen_dining_rounded);

  const QuickChoice(this.label, this.action, this.icon);

  final String label;
  final String action;
  final IconData icon;
}

/// Bouton + et ses trois raccourcis en arc de cercle. Ouvert, le voile
/// bloque tout ce qui est derrière.
class QuickAdd extends StatelessWidget {
  const QuickAdd({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onChoice,
  });

  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<QuickChoice> onChoice;

  // Quart de cercle de 112 px autour du +.
  static const _offsets = {
    QuickChoice.scan: Offset(0, 112),
    QuickChoice.food: Offset(79, 79),
    QuickChoice.dish: Offset(112, 0),
  };
  static const _colors = {
    QuickChoice.scan: Palette.lavande,
    QuickChoice.food: Palette.sauge,
    QuickChoice.dish: Palette.lilas,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final bottom = 22 + MediaQuery.paddingOf(context).bottom;
      final top = constraints.maxHeight - bottom - 60;
      return TweenAnimationBuilder<double>(
        tween: Tween(end: open ? 1 : 0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (context, t, _) => Stack(
          children: [
            if (open)
              Positioned.fill(
                child: ModalBarrier(
                  color: Palette.voile,
                  onDismiss: onToggle,
                  semanticsLabel: 'Fermer l’ajout rapide',
                ),
              ),
            if (open)
              for (final choice in QuickChoice.values)
                Positioned(
                  right: 14 + _offsets[choice]!.dx * t,
                  top: top + 2 - _offsets[choice]!.dy * t,
                  width: 68,
                  child: Opacity(opacity: t, child: _choice(choice)),
                ),
            Positioned(right: 18, top: top, child: _button(t)),
          ],
        ),
      );
    },
  );

  Widget _choice(QuickChoice choice) => Semantics(
    button: true,
    label: choice.action,
    excludeSemantics: true,
    onTap: () => onChoice(choice),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChoice(choice),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _colors[choice],
            ),
            child: Icon(choice.icon, color: Palette.encre),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              choice.label,
              style: body(13, weight: 700).copyWith(color: Palette.creme),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _button(double t) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: Color(0x5524382C), blurRadius: 14, spreadRadius: 3),
        BoxShadow(color: Palette.creme, spreadRadius: 3),
      ],
    ),
    child: SizedBox.square(
      dimension: 60,
      child: IconButton.filled(
        tooltip: open ? 'Fermer l’ajout rapide' : 'Ajouter à ma journée',
        onPressed: onToggle,
        icon: Transform.rotate(
          angle: t * 0.785398,
          child: const Icon(Icons.add_rounded, size: 28),
        ),
      ),
    ),
  );
}
