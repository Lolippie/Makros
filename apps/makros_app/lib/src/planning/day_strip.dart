import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../text.dart';
import '../theme.dart';
import '../today/meal_card.dart';

/// Sept jours. Le disque aux quatre bandes de chacun se remplit repas par
/// repas : à moitié quand il est prévu, en entier une fois mangé.
class DayStrip extends StatelessWidget {
  const DayStrip({
    super.key,
    required this.first,
    required this.plans,
    required this.isSelected,
    required this.onSelected,
  });

  final DateTime first;
  final List<PlannedMeal> plans;
  final bool Function(DateTime day) isSelected;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 7; i++)
        Expanded(child: _day(first.add(Duration(days: i)))),
    ],
  );

  Widget _day(DateTime day) {
    final selected = isSelected(day);
    final color = selected ? Palette.creme : Palette.encre;
    final plansOfDay = [
      for (final p in plans)
        if (p.date == day) p,
    ];
    final planned = {for (final p in plansOfDay) p.type};
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        onTap: () => onSelected(day),
        label: '${dayLabel(day)}, ${planned.length} repas prévus sur 4',
        child: Material(
          color: selected ? Palette.encre : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelected(day),
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 10),
              child: Column(
                children: [
                  // Sept colonnes étroites : le texte rétrécit plutôt que de
                  // déborder en gros caractères.
                  FittedBox(
                    child: Column(
                      children: [
                        Text(
                          dayShort(day),
                          style: body(13, weight: 600).copyWith(color: color),
                        ),
                        Text(
                          '${day.day}',
                          style: display(18).copyWith(color: color),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  MealDisc(
                    eaten: {
                      for (final p in plansOfDay)
                        if (p.isEaten) p.type,
                    },
                    planned: planned,
                    border: color,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Disque d'une journée, une bande par repas.
class MealDisc extends StatelessWidget {
  const MealDisc({
    super.key,
    required this.eaten,
    required this.planned,
    this.border = Palette.encre,
    this.size = 30,
  });

  final Set<MealType> eaten;
  final Set<MealType> planned;
  final Color border;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DiscPainter(eaten, planned, border),
  );
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter(this.eaten, this.planned, this.border);

  final Set<MealType> eaten;
  final Set<MealType> planned;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final band = size.width / mealsOfDay.length;
    canvas
      ..save()
      ..clipPath(Path()..addOval(rect))
      ..drawRect(rect, Paint()..color = Palette.blanc);
    for (final (i, type) in mealsOfDay.indexed) {
      final full = eaten.contains(type);
      if (!full && !planned.contains(type)) continue;
      final top = full ? 0.0 : size.height * .57;
      canvas.drawRect(
        Rect.fromLTWH(band * i, top, band, size.height - top),
        Paint()..color = toneOf(type).background,
      );
    }
    canvas
      ..restore()
      ..drawOval(
        rect.deflate(.75),
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(_DiscPainter old) =>
      old.border != border ||
      !setEquals(old.eaten, eaten) ||
      !setEquals(old.planned, planned);
}
