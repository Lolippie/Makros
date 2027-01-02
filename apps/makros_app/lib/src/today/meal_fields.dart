import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/list_box.dart';
import '../widgets/tone.dart';
import 'meal_card.dart';

/// Repas où va un ajout, et s'il est déjà mangé ou seulement prévu.
typedef Destination = ({MealType type, bool eaten});

extension DestinationText on Destination {
  String get saveLabel => eaten ? 'Ajouter' : 'Prévoir';
}

/// Repas le plus probable à cette heure.
MealType mealAt(DateTime time) => switch (time.hour * 60 + time.minute) {
  < 10 * 60 + 30 => MealType.breakfast,
  < 15 * 60 => MealType.lunch,
  < 18 * 60 + 30 => MealType.snack,
  _ => MealType.dinner,
};

/// Choix du repas, puis « Déjà mangé » si [asksEaten].
class MealFields extends StatelessWidget {
  const MealFields({
    super.key,
    required this.value,
    required this.asksEaten,
    required this.onChanged,
  });

  final Destination value;
  final bool asksEaten;
  final ValueChanged<Destination> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Semantics(
          header: true,
          child: Text('Repas', style: display(18)),
        ),
      ),
      for (final row in [
        [MealType.breakfast, MealType.lunch],
        [MealType.snack, MealType.dinner],
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _meal(row.first)),
                const SizedBox(width: 6),
                Expanded(child: _meal(row.last)),
              ],
            ),
          ),
        ),
      if (asksEaten)
        SwitchRow(
          title: 'Déjà mangé',
          detail: value.eaten
              ? 'Compté dans tes calories'
              : 'Prévu pour plus tard',
          value: value.eaten,
          onChanged: (on) => onChanged((type: value.type, eaten: on)),
        ),
    ],
  );

  Widget _meal(MealType type) {
    final tone = toneOf(type);
    final selected = type == value.type;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: tone.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: selected
              ? const BorderSide(color: Palette.encre, width: 2.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged((type: type, eaten: value.eaten)),
          child: OnTone(
            tone: tone,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected) ...[
                    const Icon(Icons.check_rounded, size: 18),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      type.label,
                      textAlign: TextAlign.center,
                      style: body(15, weight: 700),
                    ),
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
