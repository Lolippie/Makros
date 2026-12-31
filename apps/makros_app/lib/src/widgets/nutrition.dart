import 'dart:math';

import 'package:flutter/material.dart';

import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';

/// Les trois macros, puis sucres, graisses saturées, fibres et sel.
class NutrientDetail extends StatelessWidget {
  const NutrientDetail(this.nutrients, {super.key});

  final Nutrients nutrients;

  @override
  Widget build(BuildContext context) {
    final n = nutrients;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (label, grams) in [
              ('Glucides', n.carbs),
              ('Protéines', n.protein),
              ('Lipides', n.fat),
            ])
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${formatNumber(grams)} g', style: display(20)),
                      Text(label, style: body(13)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _pair(('Sucres', n.sugars), ('Graisses sat.', n.saturatedFat)),
        const SizedBox(height: 2),
        _pair(('Fibres', n.fiber), ('Sel', n.salt)),
      ],
    );
  }

  Widget _pair((String, PartialSum) left, (String, PartialSum) right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 4, child: _line(left)),
      const SizedBox(width: 16),
      Expanded(flex: 5, child: _line(right)),
    ],
  );

  Widget _line((String, PartialSum) entry) => MergeSemantics(
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      children: [
        Text(entry.$1, style: body(13)),
        Text(entry.$2.label, style: body(13, weight: 700)),
      ],
    ),
  );
}

/// Barre avec son libellé et sa valeur.
class LabeledBar extends StatelessWidget {
  const LabeledBar({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    required this.track,
  });

  final String label;
  final String value;

  /// Null : pas de repère, la barre n'est pas dessinée.
  final double? fraction;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final color = DefaultTextStyle.of(context).style.color!;
    final part = fraction;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(label, style: body(13, weight: 600)),
                Text(value, style: body(13, weight: 600)),
              ],
            ),
            if (part != null) ...[
              const SizedBox(height: 3),
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: ColoredBox(
                  color: track,
                  child: SizedBox(
                    height: 7,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: part.isFinite ? part.clamp(0, 1) : 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rond d'une macro ; vide sans cible.
class MacroRing extends StatelessWidget {
  const MacroRing({
    super.key,
    required this.label,
    required this.grams,
    required this.goal,
    required this.color,
  });

  final String label;
  final double grams;
  final double? goal;
  final Color color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        SizedBox.square(
          dimension: 84,
          child: CustomPaint(
            painter: _RingPainter(
              goal == null || goal! <= 0 ? 0 : min(1, grams / goal!),
              color,
            ),
            child: Center(
              child: SizedBox(
                width: 60,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatNumber(grams), style: display(20)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, style: body(14, weight: 700)),
        ),
        Text(
          textAlign: TextAlign.center,
          goal == null ? 'grammes' : 'sur ${formatNumber(goal!)} g',
          style: body(13),
        ),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.fraction, this.color);

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = Palette.creme;
    canvas.drawOval(rect, paint);
    canvas.drawArc(
      rect,
      -pi / 2,
      2 * pi * fraction,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color;
}
