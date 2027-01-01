import 'package:flutter/material.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';

import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/flip_tile.dart';
import '../widgets/nutrition.dart';
import '../widgets/tone.dart';

CardTone toneOf(MealType type) => switch (type) {
  MealType.breakfast => CardTone.lilas,
  MealType.lunch => CardTone.lavande,
  MealType.snack => CardTone.sauge,
  MealType.dinner => CardTone.foret,
};

/// Un repas de la journée. La carte est fixe, ses lignes se retournent.
class MealCard extends StatelessWidget {
  const MealCard({
    super.key,
    required this.type,
    required this.entries,
    required this.hint,
    required this.isModified,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
  });

  final MealType type;
  final List<JournalEntry> entries;

  /// Phrase affichée quand le repas est vide.
  final String hint;
  final bool Function(JournalEntry) isModified;
  final VoidCallback onAdd;
  final void Function(JournalEntry) onEdit;
  final void Function(JournalEntry) onRemove;

  @override
  Widget build(BuildContext context) {
    final nutrients = Nutrients([for (final e in entries) ...e.items]);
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
                      const SizedBox(height: 3),
                      Text(entries.isEmpty ? hint : shortMacros(nutrients)),
                    ],
                  ),
                ),
                if (entries.isNotEmpty)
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
                tone: toneOf(type),
                modified: isModified(entry),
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
    required this.tone,
    required this.modified,
    required this.onEdit,
    required this.onRemove,
  });

  final JournalEntry entry;
  final CardTone tone;
  final bool modified;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final nutrients = Nutrients(entry.items);
    final kcal = '${formatNumber(nutrients.kcal)} kcal';
    final count = entry.items.length;
    final detail = entry.isDish
        ? 'Plat, $count aliment${count > 1 ? 's' : ''}'
              '${modified ? ', modifié' : ''}'
        : quantityLabel(entry.item!);
    return FlipTile(
      front: (flip) => _face([
        Row(
          children: [
            Expanded(child: _title(detail)),
            Text(kcal, style: body(14, weight: 700)),
            _button(Icons.autorenew_rounded, 'Détail : ${entry.name}', flip),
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
                child: _title(entry.isDish ? kcal : '$detail, $kcal'),
              ),
            ),
            _button(
              Icons.autorenew_rounded,
              'Fermer le détail : ${entry.name}',
              flip,
            ),
            _button(
              Icons.edit_outlined,
              entry.isDish
                  ? 'Modifier le plat : ${entry.name}'
                  : 'Modifier la quantité : ${entry.name}',
              onEdit,
            ),
            _button(
              Icons.delete_outline_rounded,
              'Supprimer ${entry.name}',
              onRemove,
              filled: true,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NutrientDetail(nutrients),
              if (entry.isDish) ...[
                Divider(
                  height: 17,
                  thickness: 1,
                  color: tone.foreground.withValues(alpha: .25),
                ),
                for (final item in entry.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(child: Text(item.foodName, style: body(13))),
                        Text(quantityLabel(item), style: body(13, weight: 700)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 4),
            ],
          ),
        ),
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

  Widget _face(List<Widget> children) => Material(
    color: tone.inner,
    borderRadius: BorderRadius.circular(20),
    child: OnTone(
      tone: tone,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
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
