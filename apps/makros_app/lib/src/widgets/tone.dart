import 'package:flutter/material.dart';

import '../theme.dart';

/// Bulle décorative : disque, ou anneau si [inner] est donné. La position
/// est une fraction de la taille plus un décalage en pixels.
class Bubble {
  const Bubble(
    this.x,
    this.y,
    this.radius,
    this.color, {
    this.dx = 0,
    this.dy = 0,
    this.inner,
  });

  final double x, y, dx, dy, radius;
  final double? inner;
  final Color color;
}

class BubblesPainter extends CustomPainter {
  const BubblesPainter(this.bubbles);

  final List<Bubble> bubbles;

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bubbles) {
      final center = Offset(size.width * b.x + b.dx, size.height * b.y + b.dy);
      final inner = b.inner;
      final paint = Paint()..color = b.color;
      if (inner == null) {
        canvas.drawCircle(center, b.radius, paint);
      } else {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = b.radius - inner;
        canvas.drawCircle(center, (b.radius + inner) / 2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(BubblesPainter old) => old.bubbles != bubbles;
}

/// Fond de l'écran.
const screenBubbles = [
  Bubble(1, 0, 95, Color(0x5BE8D9F7), dy: 100),
  Bubble(0, .57, 74, Color(0x238FAF8A)),
  Bubble(.96, .92, 120, Color(0x2ABDA7E3)),
];

const menuBubbles = [
  Bubble(1, .4, 92, Color(0x1C8FAF8A)),
  Bubble(1, .56, 25, Color(0x38BDA7E3), dx: -78, inner: 16),
  Bubble(.92, 1, 130, Color(0x3F24382C)),
];

/// Couleur d'une carte, avec ses bulles.
enum CardTone {
  blanc(Palette.blanc, Palette.encre, Palette.creme, [
    Bubble(1, 0, 78, Color(0x8CE8D9F7), dx: -26, dy: 34),
    Bubble(1, 0, 11, Color(0x468FAF8A), dx: -78, dy: 126),
    Bubble(1, 0, 22, Color(0x62BDA7E3), dx: -40, dy: 150, inner: 14),
  ]),
  lilas(Palette.lilas, Palette.encre, Color(0xC7FFFDF9), [
    Bubble(1, 0, 74, Color(0x38BDA7E3), dx: -34, dy: 6),
    Bubble(.67, 0, 9, Color(0x62FFFDF9), dy: 17),
    Bubble(0, 1, 88, Color(0x46FFFDF9), dx: 8),
  ]),
  lavande(Palette.lavande, Palette.encre, Color(0xC7FFFDF9), [
    Bubble(0, 0, 82, Color(0x46E8D9F7), dx: 16),
    Bubble(.62, 0, 19, Color(0x54E8D9F7), dy: 32, inner: 12),
    Bubble(1, .72, 104, Color(0x38E8D9F7)),
  ]),
  sauge(Palette.sauge, Palette.encre, Color(0xC7FFFDF9), [
    Bubble(1, 0, 84, Color(0x2AF4F0E8), dx: -8, dy: 78),
    Bubble(.52, 0, 20, Color(0x38F4F0E8), dy: 16),
    Bubble(0, 1, 70, Color(0x2AF4F0E8), dx: 20, dy: -6),
  ]),
  foret(Palette.foret, Palette.creme, Color(0x26F4F0E8), [
    Bubble(1, 0, 62, Color(0x308FAF8A), dx: -22, dy: 10),
    Bubble(1, 0, 17, Color(0x54BDA7E3), dx: -104, dy: 26, inner: 11),
    Bubble(0, 1, 92, Color(0x3F24382C), dx: 30),
  ]);

  const CardTone(this.background, this.foreground, this.inner, this.bubbles);

  final Color background;
  final Color foreground;

  /// Lignes et pistes posées sur la carte.
  final Color inner;
  final List<Bubble> bubbles;
}

/// Carte colorée aux coins ronds, avec ses bulles figées.
class ToneCard extends StatelessWidget {
  const ToneCard({
    super.key,
    required this.tone,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 30,
    this.bubbles = true,
  });

  final CardTone tone;
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool bubbles;

  @override
  Widget build(BuildContext context) => Material(
    color: tone.background,
    borderRadius: BorderRadius.circular(radius),
    clipBehavior: Clip.antiAlias,
    child: OnTone(
      tone: tone,
      child: CustomPaint(
        painter: bubbles ? BubblesPainter(tone.bubbles) : null,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Texte et icônes lisibles sur [tone].
class OnTone extends StatelessWidget {
  const OnTone({super.key, required this.tone, required this.child});

  final CardTone tone;
  final Widget child;

  @override
  Widget build(BuildContext context) => IconTheme.merge(
    data: IconThemeData(color: tone.foreground),
    child: DefaultTextStyle(
      style: body(14).copyWith(color: tone.foreground),
      child: child,
    ),
  );
}
