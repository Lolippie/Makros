import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../nutrients.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/flip_tile.dart';
import '../widgets/nutrition.dart';
import '../widgets/tone.dart';

/// Total du jour : l'essentiel devant, chaque macro au dos.
class CalorieCard extends StatelessWidget {
  const CalorieCard({
    super.key,
    required this.eaten,
    required this.target,
    required this.weightKg,
    this.planned = false,
    this.stillPlannedKcal = 0,
    this.onDefineGoal,
  });

  /// Ce qui compte pour le jour : mangé, ou prévu si [planned].
  final Nutrients eaten;

  /// Jour à venir.
  final bool planned;

  /// Prévu aujourd'hui et pas encore mangé.
  final double stillPlannedKcal;
  final DailyTargetSnapshot? target;
  final double? weightKg;

  /// Propose de définir un objectif ; null s'il y en a déjà un.
  final VoidCallback? onDefineGoal;

  @override
  Widget build(BuildContext context) => FlipTile(front: _front, back: _back);

  String get _summary {
    final goal = target?.target;
    if (goal == null) {
      if (target != null) return 'kcal, objectif du jour à revoir';
      return planned ? 'kcal prévues' : 'kcal notées';
    }
    final calories = round10(goal.calories);
    final left = calories - eaten.kcal;
    final state = left >= 0
        ? 'reste ${formatNumber(left)}'
        : '${formatNumber(-left)} au-dessus';
    return 'sur ${formatNumber(calories)} kcal, $state';
  }

  Widget _front(VoidCallback flip) => ToneCard(
    tone: CardTone.blanc,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Calories ${planned ? 'prévues' : 'mangées'}',
                  style: body(16),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatNumber(eaten.kcal.roundToDouble()),
                    style: display(76, tracking: -.045, height: 1.05),
                  ),
                ),
                const SizedBox(height: 4),
                Text(_summary, style: body(16)),
                if (stillPlannedKcal > 0)
                  Text(
                    '${formatNumber(stillPlannedKcal)} kcal encore prévues',
                    style: body(16, weight: 700),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _band(
                    'Glucides',
                    eaten.carbs,
                    target?.target?.carbohydrates,
                    CardTone.lavande,
                  ),
                  _band(
                    'Protéines',
                    eaten.protein,
                    target?.target?.protein,
                    CardTone.sauge,
                  ),
                  _band(
                    'Lipides',
                    eaten.fat,
                    target?.target?.fat,
                    CardTone.foret,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (onDefineGoal case final define?)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 0),
            child: FilledButton(
              onPressed: define,
              child: const Text('Définir mon objectif'),
            ),
          ),
        _flipButton('Voir le détail', flip),
      ],
    ),
  );

  Widget _band(
    String label,
    double grams,
    double? goal,
    CardTone tone,
  ) => Expanded(
    child: ColoredBox(
      color: tone.background,
      child: OnTone(
        tone: tone,
        child: MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 6, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${formatNumber(grams)} g', style: display(24)),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: body(14)),
                ),
                if (goal != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('sur ${formatNumber(goal)} g', style: body(14)),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _back(VoidCallback flip) {
    final goal = target?.target;
    const reference = SecondaryNutritionConfig();
    final weight = weightKg;
    return ToneCard(
      tone: CardTone.blanc,
      bubbles: false,
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: MacroRing(
                  label: 'Glucides',
                  grams: eaten.carbs,
                  goal: goal?.carbohydrates,
                  color: Palette.lavande,
                ),
              ),
              Expanded(
                child: MacroRing(
                  label: 'Protéines',
                  grams: eaten.protein,
                  goal: goal?.protein,
                  color: Palette.sauge,
                ),
              ),
              Expanded(
                child: MacroRing(
                  label: 'Lipides',
                  grams: eaten.fat,
                  goal: goal?.fat,
                  color: Palette.foret,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _block(
            CardTone.lavande,
            'Glucides',
            _state(eaten.carbs, goal?.carbohydrates, 4),
            [
              _share('Sucres', eaten.sugars, eaten.carbs),
              if (eaten.sugars.complete)
                _rest('Autres glucides (amidon…)', eaten.sugars, eaten.carbs),
            ],
          ),
          _block(
            CardTone.sauge,
            'Protéines',
            _state(eaten.protein, goal?.protein, 4),
            [
              if (weight != null)
                (
                  'Par kilo de poids',
                  goal == null
                      ? '${formatNumber(eaten.protein / weight)} g/kg'
                      : '${formatNumber(eaten.protein / weight)} / '
                            '${formatNumber(goal.protein / weight)} g/kg',
                  goal == null ? null : eaten.protein / goal.protein,
                ),
            ],
          ),
          _block(CardTone.foret, 'Lipides', _state(eaten.fat, goal?.fat, 9), [
            if (goal == null)
              _share('Graisses saturées', eaten.saturatedFat, eaten.fat)
            else
              _against(
                'Graisses saturées',
                eaten.saturatedFat,
                goal.calories * reference.maxSaturatedFatEnergyFraction / 9,
              ),
            if (eaten.saturatedFat.complete)
              _rest('Autres graisses', eaten.saturatedFat, eaten.fat),
          ]),
          _block(CardTone.lilas, 'Fibres et sel', '', [
            _against('Fibres', eaten.fiber, reference.fiberGrams),
            _against('Sel', eaten.salt, reference.maxSaltGrams),
          ]),
          _flipButton('Revenir à l’essentiel', flip),
        ],
      ),
    );
  }

  /// « reste 84 g, 47 % des kcal ».
  String _state(double grams, double? goal, int kcalPerGram) {
    final share = '${eaten.energyShare(grams, kcalPerGram)} % des kcal';
    if (goal == null) return share;
    final left = goal - grams;
    return left >= 0
        ? 'reste ${formatNumber(left)} g, $share'
        : '${formatNumber(-left)} g au-dessus, $share';
  }

  static (String, String, double?) _share(
    String label,
    PartialSum sum,
    double whole,
  ) => (label, sum.label, sum.known && whole > 0 ? sum.value / whole : null);

  static (String, String, double?) _rest(
    String label,
    PartialSum sum,
    double whole,
  ) {
    final rest = (whole - sum.value).clamp(0.0, double.infinity);
    return (label, '${formatNumber(rest)} g', whole > 0 ? rest / whole : null);
  }

  static (String, String, double?) _against(
    String label,
    PartialSum sum,
    double reference,
  ) => (
    label,
    '${sum.label} / ${formatNumber(reference)} g',
    sum.known ? sum.value / reference : null,
  );

  Widget _block(
    CardTone tone,
    String title,
    String state,
    List<(String, String, double?)> bars,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: ToneCard(
      tone: tone,
      radius: 16,
      bubbles: false,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(title, style: display(16)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  state,
                  textAlign: TextAlign.end,
                  style: body(13, weight: 600),
                ),
              ),
            ],
          ),
          for (final (label, value, fraction) in bars)
            LabeledBar(
              label: label,
              value: value,
              fraction: fraction,
              track: tone == CardTone.foret
                  ? tone.inner
                  : const Color(0x8CFFFDF9),
            ),
        ],
      ),
    ),
  );

  Widget _flipButton(String label, VoidCallback flip) => TextButton(
    onPressed: flip,
    style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
    child: Text(
      label,
      style: body(
        14,
        weight: 700,
      ).copyWith(decoration: TextDecoration.underline),
    ),
  );
}
