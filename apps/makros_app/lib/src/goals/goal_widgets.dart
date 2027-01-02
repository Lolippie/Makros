import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/list_box.dart';
import '../widgets/tone.dart';
import 'goal_text.dart';

/// Avancement du parcours.
class StepsBar extends StatelessWidget {
  const StepsBar(this.step, {super.key});

  static const count = 5;
  final int step;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Étape $step sur $count',
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
      child: Row(
        spacing: 5,
        children: [
          for (var i = 1; i <= count; i++)
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: i <= step ? Palette.sauge : const Color(0x1F24382C),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Titre de partie dans une page.
class PartTitle extends StatelessWidget {
  const PartTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Semantics(header: true, child: Text(text, style: display(22))),
  );
}

/// Texte courant, aligné avec les titres.
class Say extends StatelessWidget {
  const Say(this.text, {super.key, this.size = 14});

  /// Précision sous un champ ou un choix.
  const Say.small(this.text, {super.key}) : size = 13;

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
    child: Text(text, style: body(size)),
  );
}

/// Information à lire, sur fond lilas.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.lead});

  /// Début en gras.
  final String? lead;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: ToneCard(
      tone: CardTone.lilas,
      radius: 20,
      bubbles: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Text.rich(
        TextSpan(
          children: [
            if (lead != null)
              TextSpan(text: '$lead ', style: body(14, weight: 700)),
            TextSpan(text: text),
          ],
        ),
      ),
    ),
  );
}

class RadioMark extends StatelessWidget {
  const RadioMark(this.selected, {super.key});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Palette.encre, width: selected ? 8 : 2),
    ),
  );
}

/// Ligne à choix unique.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    this.detail,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: LightRow(
        title: title,
        detail: detail,
        onTap: onTap,
        color: selected ? Palette.lilas : Palette.blanc,
        // Dans la zone touchable, contrairement à trailing.
        mark: RadioMark(selected),
      ),
    ),
  );
}

/// Ligne avec un interrupteur.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.detail,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: LightRow(
      title: title,
      detail: detail,
      onTap: () => onChanged(!value),
      trailing: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: const WidgetStatePropertyAll(Palette.encre),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Palette.sauge
                : Palette.blanc,
          ),
          trackOutlineColor: const WidgetStatePropertyAll(Palette.encre),
        ),
      ),
    ),
  );
}

/// Ligne qui ouvre une modification.
class OpenRow extends StatelessWidget {
  const OpenRow({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.selected = false,
    required this.onTap,
  });

  final String title;
  final String? detail;
  final String? value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: LightRow(
        title: title,
        detail: detail,
        value: value,
        onTap: onTap,
        color: selected ? Palette.lilas : Palette.blanc,
        mark: const Icon(Icons.chevron_right_rounded, size: 22),
      ),
    ),
  );
}

/// Valeur réglée avec moins et plus.
class StepperRow extends StatelessWidget {
  const StepperRow({
    super.key,
    required this.label,
    required this.value,
    required this.less,
    required this.more,
    required this.onLess,
    required this.onMore,
  });

  final String label;
  final String value;

  /// Noms des boutons pour un lecteur d'écran.
  final String less;
  final String more;

  /// Null à la limite.
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: Palette.blanc,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Expanded(child: Text(label, style: body(15, weight: 700))),
            IconButton(
              tooltip: less,
              onPressed: onLess,
              icon: const Icon(Icons.remove_rounded),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  style: body(17, weight: 700),
                ),
              ),
            ),
            IconButton(
              tooltip: more,
              onPressed: onMore,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Date tapée au clavier, barres ajoutées toutes seules.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.controller,
    required this.validator,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: label,
    controller: controller,
    validator: validator,
    helper: 'Jour, mois, année : 14/03/1998',
    keyboardType: TextInputType.number,
    formatters: const [_DateFormatter()],
  );
}

class _DateFormatter extends TextInputFormatter {
  const _DateFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 8) digits = digits.substring(0, 8);
    final parts = [
      digits.substring(0, min(2, digits.length)),
      if (digits.length > 2) digits.substring(2, min(4, digits.length)),
      if (digits.length > 4) digits.substring(4),
    ];
    final text = parts.join('/');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Glucides, protéines et lipides d'une cible, en grammes par jour.
class MacroBands extends StatelessWidget {
  const MacroBands({
    super.key,
    required this.carbs,
    required this.protein,
    required this.fat,
  });

  final double carbs;
  final double protein;
  final double fat;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, grams, tone) in [
            ('Glucides', carbs, CardTone.lavande),
            ('Protéines', protein, CardTone.sauge),
            ('Lipides', fat, CardTone.foret),
          ])
            Expanded(
              child: ColoredBox(
                color: tone.background,
                child: OnTone(
                  tone: tone,
                  child: MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 4, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (text, style) in [
                            ('${formatNumber(grams)} g', display(20)),
                            (label, body(14)),
                          ])
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(text, style: style),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Calories de chaque jour d'une semaine.
class WeekBars extends StatelessWidget {
  const WeekBars(this.days, {super.key});

  final List<DailyNutritionTarget> days;

  @override
  Widget build(BuildContext context) {
    final highest = days.map((d) => d.caloriesKcal).reduce(max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: [
            for (final d in days)
              '${dayShort(d.date)} ${kcalLabel(d.caloriesKcal)}',
          ].join(', '),
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
            decoration: BoxDecoration(
              color: Palette.blanc,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 5,
              children: [
                for (final d in days)
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatNumber(round10(d.caloriesKcal)),
                            style: body(12, weight: 700),
                          ),
                        ),
                        Container(
                          height: 84 * d.caloriesKcal / highest,
                          margin: const EdgeInsets.only(top: 4, bottom: 6),
                          decoration: BoxDecoration(
                            color: _color(d.hasActivity),
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            dayShort(d.date),
                            style: body(12, weight: 600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
          child: Wrap(
            spacing: 14,
            children: [
              for (final (label, active) in const [
                ('Sport', true),
                ('Repos', false),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _color(active),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    Text(label, style: body(13)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  static Color _color(bool active) => active ? Palette.sauge : Palette.lilas;
}

/// Étapes d'un calcul, une par ligne.
class CalculationTable extends StatelessWidget {
  const CalculationTable(this.rows, {super.key});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    decoration: BoxDecoration(
      color: Palette.blanc,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        for (final (i, (label, value)) in rows.indexed)
          MergeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: i == 0
                  ? null
                  : const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0x2424382C))),
                    ),
              // En gros texte, la valeur passe sous le libellé.
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(label, style: body(15)),
                  Text(value, style: body(15, weight: 700)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Lien souligné.
class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      child: Text(
        label,
        style: body(
          14,
          weight: 700,
        ).copyWith(decoration: TextDecoration.underline),
      ),
    ),
  );
}
