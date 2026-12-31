import 'package:flutter/material.dart';

import '../theme.dart';

/// Logo : disque aux quatre bandes de la charte.
void paintLogo(Canvas canvas, Offset center, double radius) {
  const bands = [Palette.lilas, Palette.lavande, Palette.sauge, Palette.foret];
  final box = Rect.fromCircle(center: center, radius: radius);
  final width = box.width / bands.length;
  canvas
    ..save()
    ..clipPath(Path()..addOval(box));
  for (final (i, color) in bands.indexed) {
    // Jusqu'au bord droit : la bande suivante recouvre, sans interstice.
    canvas.drawRect(
      Rect.fromLTRB(box.left + i * width, box.top, box.right, box.bottom),
      Paint()..color = color,
    );
  }
  canvas.restore();
}

class LogoDisc extends StatelessWidget {
  const LogoDisc({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      paintLogo(canvas, size.center(Offset.zero), size.shortestSide / 2);

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
