import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../text.dart';
import '../theme.dart';
import '../today/meal_card.dart';

/// Sept jours. Le disque aux quatre bandes de chacun se remplit repas par
/// repas.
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
    final types = {
      for (final p in plans)
        if (p.date == day) p.type,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        onTap: () => onSelected(day),
        label: '${dayLabel(day)}, ${types.length} repas prévus sur 4',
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
                  CustomPaint(
                    size: const Size.square(30),
                    painter: _DiscPainter(types, color),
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

class _DiscPainter extends CustomPainter {
  const _DiscPainter(this.types, this.border);

  final Set<MealType> types;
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
      if (!types.contains(type)) continue;
      canvas.drawRect(
        Rect.fromLTWH(band * i, 0, band, size.height),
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
      old.types.length != types.length ||
      !old.types.containsAll(types);
}
