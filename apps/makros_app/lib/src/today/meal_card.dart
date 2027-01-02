import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/flip_tile.dart';
import '../widgets/nutrition.dart';
import '../widgets/tone.dart';
import 'day_entry.dart';

CardTone toneOf(MealType type) => switch (type) {
  MealType.breakfast => CardTone.lilas,
  MealType.lunch => CardTone.lavande,
  MealType.snack => CardTone.sauge,
  MealType.dinner => CardTone.foret,
};

/// Un repas de la journée : ce qui est mangé et ce qui est prévu. La carte
/// est fixe, ses lignes se retournent.
class MealCard extends StatelessWidget {
  const MealCard({
    super.key,
    required this.type,
    required this.entries,
    required this.isFuture,
    required this.onAdd,
    required this.onEat,
    required this.onEdit,
    required this.onRemove,
  });

  final MealType type;
  final List<DayEntry> entries;

  /// Jour à venir : le total compte ce qui est prévu, et rien ne peut encore
  /// être marqué comme mangé.
  final bool isFuture;
  final VoidCallback onAdd;
  final void Function(DayEntry) onEat;
  final void Function(DayEntry) onEdit;
  final void Function(DayEntry) onRemove;

  @override
  Widget build(BuildContext context) {
    final counted = [
      for (final e in entries)
        if (isFuture || !e.isPlanned) e,
    ];
    final nutrients = Nutrients([for (final e in counted) ...e.items]);
    return ToneCard(
      tone: toneOf(type),
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(type.label, style: display(25)),
                      ),
                      if (entries.isEmpty || counted.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          counted.isNotEmpty
                              ? shortMacros(nutrients)
                              : isFuture
                              ? 'Rien de prévu.'
                              : 'Rien de noté.',
                        ),
                      ],
                    ],
                  ),
                ),
                if (counted.isNotEmpty)
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatNumber(nutrients.kcal),
                          style: display(36, tracking: -.04, height: .95),
                        ),
                        Text('kcal', style: body(13, weight: 600)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final entry in entries)
            Padding(
              key: ValueKey(entry.id),
              padding: const EdgeInsets.only(bottom: 6),
              child: _EntryTile(
                entry: entry,
                dark: type == MealType.dinner,
                onEat: entry.isPlanned && !entry.isLost && !isFuture
                    ? () => onEat(entry)
                    : null,
                onEdit: () => onEdit(entry),
                onRemove: () => onRemove(entry),
              ),
            ),
          FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              backgroundColor: Palette.creme,
              foregroundColor: Palette.encre,
            ),
            child: Text(
              'Ajouter un élément',
              semanticsLabel: 'Ajouter un élément : ${type.label}',
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.dark,
    required this.onEat,
    required this.onEdit,
    required this.onRemove,
  });

  final DayEntry entry;

  /// Posée sur la carte foncée du dîner.
  final bool dark;

  /// Null si rien à marquer comme mangé.
  final VoidCallback? onEat;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  Color get _color => switch ((dark, entry.isPlanned)) {
    (true, false) => const Color(0xEBF4F0E8),
    (true, true) => const Color(0xFFC5D5C1),
    (false, false) => const Color(0xC7FFFDF9),
    (false, true) => const Color(0x66FFFDF9),
  };

  @override
  Widget build(BuildContext context) {
    final kcal = '${formatNumber(entry.nutrients.kcal)} kcal';
    final name = entry.name;
    return FlipTile(
      front: (flip) => _face([
        Row(
          children: [
            Expanded(
              child: _title(
                entry.isPlanned && !entry.isLost
                    ? 'Prévu, ${entry.detail}, $kcal'
                    : entry.detail,
              ),
            ),
            if (!entry.isPlanned)
              Text(kcal, style: body(14, weight: 700))
            else if (onEat case final eat?)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: OutlinedButton(
                  onPressed: eat,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: body(13, weight: 700),
                  ),
                  child: Text(
                    'Mangé',
                    semanticsLabel: 'Marquer comme mangé : $name',
                  ),
                ),
              ),
            _button(Icons.autorenew_rounded, 'Détail : $name', flip),
          ],
        ),
      ]),
      back: (flip) => _face([
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _title(
                  entry.isLost
                      ? entry.detail
                      : entry.isDish && !entry.isPlanned
                      ? kcal
                      : '${entry.detail}, $kcal',
                ),
              ),
            ),
            _button(Icons.autorenew_rounded, 'Fermer le détail : $name', flip),
            if (!entry.isLost)
              _button(
                Icons.edit_outlined,
                entry.isDish
                    ? 'Modifier le plat : $name'
                    : 'Modifier la quantité : $name',
                onEdit,
              ),
            _button(
              Icons.delete_outline_rounded,
              'Supprimer $name',
              onRemove,
              filled: true,
            ),
          ],
        ),
        if (!entry.isLost) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NutrientDetail(entry.nutrients),
                if (entry.isDish) ...[
                  Divider(
                    height: 17,
                    thickness: 1,
                    color: Palette.encre.withValues(alpha: .25),
                  ),
                  for (final item in entry.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(child: Text(item.foodName, style: body(13))),
                          Text(
                            quantityLabel(item),
                            style: body(13, weight: 700),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ]),
    );
  }

  Widget _title(String detail) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(entry.name, style: body(15, weight: 700)),
      Text(detail, style: body(13)),
    ],
  );

  Widget _face(List<Widget> children) => CustomPaint(
    foregroundPainter: entry.isPlanned ? const _DashedBorder() : null,
    child: Material(
      color: _color,
      borderRadius: BorderRadius.circular(20),
      child: OnTone(
        // Lignes toujours claires, même sur la carte foncée.
        tone: CardTone.blanc,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );

  Widget _button(
    IconData icon,
    String tooltip,
    VoidCallback onPressed, {
    bool filled = false,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    iconSize: 21,
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    padding: EdgeInsets.zero,
    style: filled
        ? IconButton.styleFrom(
            backgroundColor: Palette.encre,
            foregroundColor: Palette.creme,
          )
        : null,
    icon: Icon(icon),
  );
}

/// Contour en pointillés d'une ligne prévue.
class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Palette.encre
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.75),
          const Radius.circular(19),
        ),
      );
    for (final PathMetric metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 9) {
        canvas.drawPath(metric.extractPath(at, at + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}
