import 'package:flutter/material.dart';
import 'package:flutter_flip_card/flutter_flip_card.dart';

/// Carte qui se retourne au toucher et prend la hauteur de la face visible.
class FlipTile extends StatefulWidget {
  const FlipTile({super.key, required this.front, required this.back});

  final Widget Function(VoidCallback flip) front;
  final Widget Function(VoidCallback flip) back;

  @override
  State<FlipTile> createState() => _FlipTileState();
}

class _FlipTileState extends State<FlipTile> {
  final _controller = FlipCardController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _flip() =>
      _controller.flip(animate: !MediaQuery.disableAnimationsOf(context));

  @override
  Widget build(BuildContext context) => GestureDetector(
    // Le bouton de chaque face porte l'action pour les lecteurs d'écran.
    excludeFromSemantics: true,
    behavior: HitTestBehavior.opaque,
    onTap: _flip,
    child: AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: FlipCard(
        controller: _controller,
        animationDuration: const Duration(milliseconds: 500),
        frontWidget: widget.front(_flip),
        backWidget: widget.back(_flip),
      ),
    ),
  );
}
