import 'package:flutter/material.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/sheet.dart';
import 'goal_text.dart';
import 'goal_widgets.dart';

/// Oui ou non ; fermer vaut non.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  Widget? highlight,
  required String yes,
  required String no,
}) async =>
    await openSheet<bool>(
      context,
      Builder(
        builder: (context) => SheetFrame(
          title: title,
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (highlight != null) ...[
                  highlight,
                  const SizedBox(height: 12),
                ],
                Text(text),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(no),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ),
    ) ??
    false;

/// « 1 740 → 2 090 kcal ».
class KcalChange extends StatelessWidget {
  const KcalChange({super.key, required this.from, required this.to});

  final double from;
  final double to;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'De ${kcalLabel(from)} à ${kcalLabel(to)}',
    excludeSemantics: true,
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      children: [
        Text(formatNumber(round10(from)), style: display(38, tracking: -.04)),
        const Icon(Icons.arrow_forward_rounded),
        Text(formatNumber(round10(to)), style: display(38, tracking: -.04)),
        Text('kcal', style: body(15, weight: 600)),
      ],
    ),
  );
}

Future<void> _read(
  BuildContext context,
  String title,
  List<(String?, String)> parts,
) => openSheet<void>(
  context,
  Builder(
    builder: (context) => SheetFrame(
      title: title,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (lead, text) in parts)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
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
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    ),
  ),
);

/// Études derrière chaque étape du calcul.
Future<void> openSources(BuildContext context) =>
    _read(context, 'D’où viennent ces calculs', const [
      (
        'Ton corps au repos.',
        'Formule de Mifflin et St Jeor (1990), établie sur 498 adultes '
            'mesurés.',
      ),
      (
        'Ta journée.',
        'Coefficients de 1,4 à 1,8, d’après les repères de l’EFSA (2013) et '
            'la synthèse de Westerterp (2013) sur des dépenses mesurées. Le '
            'lien avec tes pas est un repère choisi par Makros.',
      ),
      (
        'Ton sport.',
        'Seuls 75 % sont comptés : sur 1 754 adultes, le corps compense en '
            'moyenne 28 % de l’activité en plus (Careau, 2021).',
      ),
      (
        'Ton rythme.',
        'Chez des athlètes, réduire de 19 % a mieux préservé le muscle que '
            'réduire de 30 % (Garthe, 2011).',
      ),
      (
        'Le suivi.',
        'Tenir compte des pas et ajuster selon la tendance du poids : une '
            'approche inspirée de Lucas Gouiffes. Les formules ne sont pas '
            'les siennes, et Makros n’est pas affilié à lui.',
      ),
    ]);

Future<void> openDisclaimer(BuildContext context) =>
    _read(context, medicalDisclaimerTitle, [
      (null, medicalDisclaimerIntro),
      (
        null,
        '$medicalDisclaimerAdvice :\n'
            '${medicalDisclaimerCases.map((c) => '• $c').join('\n')}',
      ),
    ]);

/// Par paliers (vrai) ou directement (faux) ; null si la feuille est fermée.
Future<bool?> askSteps(
  BuildContext context, {
  required double from,
  required double to,
}) => openSheet<bool>(context, _StepsSheet(from: from, to: to));

class _StepsSheet extends StatefulWidget {
  const _StepsSheet({required this.from, required this.to});

  final double from;
  final double to;

  @override
  State<_StepsSheet> createState() => _StepsSheetState();
}

class _StepsSheetState extends State<_StepsSheet> {
  late final _rises = widget.to > widget.from;
  late var _steps = _rises;

  @override
  Widget build(BuildContext context) {
    final weeks = ((widget.to - widget.from).abs() / transitionStepCalories)
        .ceil();
    return SheetFrame(
      title:
          'De ${formatNumber(round10(widget.from))} à '
          '${kcalLabel(widget.to)}',
      subtitle: _rises
          ? 'Remonter par paliers aide à retrouver ses repères et sa faim.'
          : 'Les deux marchent. Par paliers, c’est plus facile à suivre.',
      content: SingleChildScrollView(
        child: Column(
          children: [
            ChoiceRow(
              title: 'Par paliers${_rises ? ', conseillé' : ''}',
              detail: '100 kcal par semaine, pendant $weeks semaines',
              selected: _steps,
              onTap: () => setState(() => _steps = true),
            ),
            ChoiceRow(
              title: 'Directement',
              detail: '${kcalLabel(widget.to)} dès demain',
              selected: !_steps,
              onTap: () => setState(() => _steps = false),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Retour'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _steps),
          child: const Text('Valider'),
        ),
      ],
    );
  }
}

/// Choix d'une valeur parmi [options] (valeur, titre, précision).
Future<T?> chooseOne<T extends Object>(
  BuildContext context, {
  required String title,
  required T selected,
  required List<(T, String, String?)> options,
}) => openSheet<T>(
  context,
  _ChoiceSheet<T>(title: title, selected: selected, options: options),
);

class _ChoiceSheet<T extends Object> extends StatefulWidget {
  const _ChoiceSheet({
    required this.title,
    required this.selected,
    required this.options,
  });

  final String title;
  final T selected;
  final List<(T, String, String?)> options;

  @override
  State<_ChoiceSheet<T>> createState() => _ChoiceSheetState<T>();
}

class _ChoiceSheetState<T extends Object> extends State<_ChoiceSheet<T>> {
  late var _value = widget.selected;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.title,
    content: SingleChildScrollView(
      child: Column(
        children: [
          for (final (value, title, detail) in widget.options)
            ChoiceRow(
              title: title,
              detail: detail,
              selected: value == _value,
              onTap: () => setState(() => _value = value),
            ),
        ],
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _value),
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

/// Saisie d'une valeur. [parse] rend null si le texte n'est pas valide ;
/// [problem] dit alors pourquoi.
Future<T?> enterValue<T extends Object>(
  BuildContext context, {
  required String title,
  required String initial,
  required T? Function(String text) parse,
  required String? Function(T? value) problem,
  required Widget Function(
    TextEditingController controller,
    FormFieldValidator<String> validator,
  )
  field,
  String? subtitle,
  String? Function(T? value)? warning,
  String? footer,
}) => openSheet<T>(
  context,
  _ValueSheet<T>(
    title: title,
    subtitle: subtitle,
    initial: initial,
    parse: parse,
    problem: problem,
    field: field,
    warning: warning,
    footer: footer,
  ),
);

class _ValueSheet<T extends Object> extends StatefulWidget {
  const _ValueSheet({
    required this.title,
    required this.subtitle,
    required this.initial,
    required this.parse,
    required this.problem,
    required this.field,
    required this.warning,
    required this.footer,
  });

  final String title;
  final String? subtitle;
  final String initial;
  final T? Function(String text) parse;
  final String? Function(T? value) problem;
  final Widget Function(TextEditingController, FormFieldValidator<String>)
  field;
  final String? Function(T? value)? warning;
  final String? footer;

  @override
  State<_ValueSheet<T>> createState() => _ValueSheetState<T>();
}

class _ValueSheetState<T extends Object> extends State<_ValueSheet<T>> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.title,
    subtitle: widget.subtitle,
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            widget.field(
              _controller,
              (text) => widget.problem(widget.parse(text!)),
            ),
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                final warning = widget.warning?.call(
                  widget.parse(_controller.text),
                );
                return warning == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(warning, style: body(14, weight: 700)),
                        ),
                      );
              },
            ),
            if (widget.footer != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(widget.footer!, style: body(13)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, widget.parse(_controller.text));
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

/// Maintien indiqué par l'utilisateur ; [value] null : estimation de Makros.
typedef MaintenanceChoice = ({double? value});

/// [estimate] : maintien selon la formule.
Future<MaintenanceChoice?> askMaintenance(
  BuildContext context, {
  required double? current,
  required double estimate,
}) => enterValue<MaintenanceChoice>(
  context,
  title: 'Ton maintien',
  subtitle:
      'Les calories qui gardent ton poids stable, sport compris. Makros '
      'l’estime à ${kcalLabel(estimate)}.',
  initial: current == null ? '' : '${current.round()}',
  parse: (text) {
    if (text.trim().isEmpty) return (value: null);
    final value = parseNumber(text);
    return value != null &&
            value >= UserProfile.minimumMaintenanceKcal &&
            value <= UserProfile.maximumMaintenanceKcal
        ? (value: value)
        : null;
  },
  problem: (choice) =>
      choice == null ? 'Indique une valeur entre 1 000 et 6 000 kcal.' : null,
  warning: (choice) {
    final value = choice?.value;
    return value != null && (value - estimate).abs() > estimate * .25
        ? 'C’est loin de l’estimation. Garde cette valeur si elle vient '
              'd’un vrai suivi.'
        : null;
  },
  field: (controller, validator) => LabeledField(
    label: 'Mon maintien, en kcal par jour',
    controller: controller,
    validator: validator,
    decimal: true,
  ),
  footer:
      'Laisse vide pour utiliser l’estimation. Avec quatre semaines de repas '
      'et de pesées, Makros la corrige avec tes vrais chiffres.',
);

/// Répartition choisie ; [value] null : valeurs conseillées.
typedef MacroChoice = ({({double protein, double fat})? value});

class MacroSheet extends StatefulWidget {
  const MacroSheet({
    super.key,
    required this.goal,
    required this.averageKcal,
    required this.referenceWeightKg,
  });

  final UserGoal goal;
  final double averageKcal;

  /// Poids du calcul des grammes par kilo.
  final double referenceWeightKg;

  @override
  State<MacroSheet> createState() => _MacroSheetState();
}

class _MacroSheetState extends State<MacroSheet> {
  late final _advised = const NutritionRecommendationService().recommend(
    switch (widget.goal.type) {
      GoalType.cut => NutritionGoalType.cut,
      GoalType.maintenance => NutritionGoalType.maintenance,
      GoalType.bulk => NutritionGoalType.bulk,
    },
  );
  late var _protein =
      widget.goal.proteinGramsPerKg ?? _advised.proteinGramsPerKg;
  late var _fat = widget.goal.fatGramsPerKg ?? _advised.fatGramsPerKg;

  bool get _isAdvised =>
      _protein == _advised.proteinGramsPerKg && _fat == _advised.fatGramsPerKg;

  static double _moved(double value, int tenths) =>
      ((value * 10).round() + tenths) / 10;

  @override
  Widget build(BuildContext context) {
    final protein = _protein * widget.referenceWeightKg;
    final fat = _fat * widget.referenceWeightKg;
    final carbs = (widget.averageKcal - 4 * protein - 9 * fat) / 4;
    return SheetFrame(
      title: 'Répartition',
      subtitle:
          'En grammes par kilo de poids, pour '
          '${kcalLabel(widget.averageKcal)}. Les glucides prennent le reste.',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(
              'Protéines',
              'de protéines',
              _protein,
              UserGoal.proteinRange,
              (v) => _protein = v,
            ),
            _row('Lipides', 'de lipides', _fat, UserGoal.fatRange, (v) {
              _fat = v;
            }),
            const SizedBox(height: 6),
            if (carbs < 0)
              Semantics(
                liveRegion: true,
                child: Text(
                  'Il ne reste rien pour les glucides : baisse les protéines '
                  'ou les lipides.',
                  style: body(14, weight: 700),
                ),
              )
            else
              MacroBands(carbs: carbs, protein: protein, fat: fat),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _isAdvised
                  ? null
                  : () => setState(() {
                      _protein = _advised.proteinGramsPerKg;
                      _fat = _advised.fatGramsPerKg;
                    }),
              child: const Text('Revenir aux valeurs conseillées'),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: carbs < 0
              ? null
              : () => Navigator.pop<MacroChoice>(context, (
                  value: _isAdvised ? null : (protein: _protein, fat: _fat),
                )),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }

  Widget _row(
    String label,
    String what,
    double value,
    ({double min, double max}) range,
    void Function(double value) set,
  ) => StepperRow(
    label: label,
    value: formatNumber(value),
    less: 'Moins $what',
    more: 'Plus $what',
    onLess: value > range.min
        ? () => setState(() => set(_moved(value, -1)))
        : null,
    onMore: value < range.max
        ? () => setState(() => set(_moved(value, 1)))
        : null,
  );
}
