import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../account/account.dart';
import '../data/app_storage.dart';
import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/list_box.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'goal_draft.dart';
import 'goal_sheets.dart';
import 'goal_text.dart';
import 'goal_widgets.dart';
import 'profile_state.dart';
import 'sport_editor.dart';

/// Définit un premier objectif, ou en change avec [change]. Rend le message à
/// afficher, ou null si rien n'a été enregistré.
Future<String?> openGoalFlow(BuildContext context, {bool change = false}) {
  // Un message encore affiché cacherait le bouton du parcours.
  ScaffoldMessenger.of(context).removeCurrentSnackBar();
  return Navigator.push<String>(
    context,
    MaterialPageRoute(builder: (_) => GoalFlow(change: change)),
  );
}

enum _Step { disclaimer, you, underage, day, sport, type, pace, result }

/// Parcours d'objectif. Rien n'est enregistré avant le dernier bouton, sauf
/// l'accord sur l'avertissement médical.
class GoalFlow extends ConsumerStatefulWidget {
  const GoalFlow({super.key, required this.change});

  final bool change;

  @override
  ConsumerState<GoalFlow> createState() => _GoalFlowState();
}

class _GoalFlowState extends ConsumerState<GoalFlow> {
  final _form = GlobalKey<FormState>();
  final _birthDate = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _targetWeight = TextEditingController();

  GoalDraft? _draft;
  Object? _error;

  /// Écrans traversés ; le dernier est affiché.
  final _path = <_Step>[];

  /// Le choix du sexe manque au moment de continuer.
  var _genderMissing = false;
  var _customPace = false;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_birthDate, _height, _weight, _targetWeight]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final state = await ref.read(profileStateProvider.future);
      if (!mounted) return;
      final draft = GoalDraft(state);
      String input(double? value) => value == null ? '' : formatInput(value);
      _birthDate.text = draft.birthDate == null
          ? ''
          : shortDate(draft.birthDate!);
      _height.text = input(draft.height);
      _weight.text = input(draft.weight);
      _targetWeight.text = input(draft.targetWeight);
      setState(() {
        _error = null;
        _draft = draft;
        _customPace = _isCustom(draft);
        _path.add(
          state.needsDisclaimer
              ? _Step.disclaimer
              : widget.change
              ? _Step.type
              : _Step.you,
        );
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  static bool _isCustom(GoalDraft d) =>
      d.type != null &&
      d.type != GoalType.maintenance &&
      !d.type!.paces.any((p) => p.$2 == d.percent);

  void _next(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() => _path.add(step));
  }

  void _back() {
    FocusScope.of(context).unfocus();
    if (_path.length < 2) return Navigator.pop(context);
    setState(_path.removeLast);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _path.length < 2,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        // Un écran par étape : le défilement repart du haut.
        body: KeyedSubtree(
          key: ValueKey(_path.lastOrNull),
          child: switch (_path.lastOrNull) {
            null => PageFrame(
              title: 'Ton objectif',
              back: true,
              children: [
                LoadState(
                  failed: _error != null,
                  onRetry: () {
                    setState(() => _error = null);
                    ref.invalidate(profileStateProvider);
                    _load();
                  },
                ),
              ],
            ),
            _Step.disclaimer => _disclaimer(),
            _Step.you => _you(_draft!),
            _Step.underage => UnderagePage(
              onDone: () => Navigator.pop(context),
            ),
            _Step.day => _day(_draft!),
            _Step.sport => _sport(_draft!),
            _Step.type => _type(_draft!),
            _Step.pace => _pace(_draft!),
            _Step.result => _result(_draft!),
          },
        ),
      ),
    ),
  );

  Widget _page(
    String title,
    List<Widget> children, {
    required String action,
    required VoidCallback? onAction,
    int? step,
  }) => PageFrame(
    title: title,
    back: true,
    action: FilledButton(onPressed: onAction, child: Text(action)),
    children: [if (step != null && !widget.change) StepsBar(step), ...children],
  );

  Widget _disclaimer() => PageFrame(
    title: 'Avant de commencer',
    back: true,
    actionSpace: 152,
    action: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FilledButton(
          onPressed: () async {
            final done = await attempt(context, () async {
              await ref
                  .read(consentServiceProvider)
                  .acceptMedicalDisclaimer(_draft!.state.userId);
              return true;
            });
            if (done == null || !mounted) return;
            setState(() {
              _path
                ..clear()
                ..add(widget.change ? _Step.type : _Step.you);
            });
          },
          child: const Text('J’ai compris, continuer'),
        ),
        OutlinedButton(
          onPressed: () =>
              Navigator.pop(context, 'Tu pourras le faire depuis le menu'),
          child: const Text('Rester sans objectif'),
        ),
      ],
    ),
    children: [
      const _Statement(
        tone: CardTone.lilas,
        title: medicalDisclaimerTitle,
        text: medicalDisclaimerIntro,
      ),
      const PartTitle(medicalDisclaimerAdvice),
      for (final item in medicalDisclaimerCases)
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              ExcludeSemantics(child: Text('•', style: body(16))),
              Expanded(child: Text(item, style: body(16))),
            ],
          ),
        ),
      const SizedBox(height: 8),
      const Say(
        'Tu peux noter tes repas sans objectif, aussi longtemps que tu veux.',
      ),
    ],
  );

  Widget _you(GoalDraft d) => _page(
    'Toi',
    step: 1,
    action: 'Continuer',
    onAction: () {
      final valid = _form.currentState!.validate();
      setState(() => _genderMissing = d.gender == null);
      if (!valid || d.gender == null) return;
      d
        ..birthDate = parseShortDate(_birthDate.text)
        ..height = parseNumber(_height.text)
        ..weight = parseNumber(_weight.text);
      final adult =
          ageOn(d.birthDate!, d.state.today) >=
          defaultNutritionCalculationConfig.minimumAdultAge;
      _next(adult ? _Step.day : _Step.underage);
    },
    [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DateField(
              label: 'Date de naissance',
              controller: _birthDate,
              validator: (text) =>
                  birthDateProblem(parseShortDate(text!), d.state.today),
            ),
            const SizedBox(height: 16),
            Text('Sexe utilisé par la formule', style: body(14, weight: 600)),
            const SizedBox(height: 4),
            PillTabs(
              labels: [for (final g in _genders) g.label],
              selected: d.gender == null ? -1 : _genders.indexOf(d.gender!),
              onSelected: (i) => setState(() {
                d.gender = _genders[i];
                _genderMissing = false;
                if (d.gender == Gender.male) d.pregnant = false;
              }),
            ),
            if (_genderMissing)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Choisis l’un des deux.',
                    style: body(13, weight: 700),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const Say.small(
              'La formule n’existe que pour ces deux cas. Choisis celui qui '
              'correspond le mieux à ton corps aujourd’hui.',
            ),
            LabeledField(
              label: 'Taille, en cm',
              controller: _height,
              decimal: true,
              validator: (text) => heightProblem(parseNumber(text!)),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Poids, en kg',
              controller: _weight,
              decimal: true,
              validator: (text) => weightProblem(parseNumber(text!)),
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
      if (d.gender == Gender.female)
        SwitchRow(
          title: 'Enceinte ou j’allaite',
          detail: 'Makros ne propose alors aucune perte de poids',
          value: d.pregnant,
          onChanged: (value) => setState(() => d.pregnant = value),
        ),
      const SizedBox(height: 6),
      const Say.small(
        'Ces informations restent sur ton téléphone. Avec un compte, elles '
        'sont aussi sauvegardées pour toi. Jamais vendues, jamais de pub.',
      ),
    ],
  );

  static const _genders = [Gender.female, Gender.male];

  Widget _day(GoalDraft d) => _page(
    'Ta journée',
    step: 2,
    action: d.level == null ? 'Choisis ta journée' : 'Continuer',
    onAction: d.level == null ? null : () => _next(_Step.sport),
    [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Une journée normale, '),
              TextSpan(
                text: 'sans compter le sport',
                style: body(14, weight: 700),
              ),
              const TextSpan(
                text:
                    '. Dans le doute, regarde tes pas sur ton '
                    'téléphone.',
              ),
            ],
          ),
        ),
      ),
      for (final level in ActivityLevel.values)
        ChoiceRow(
          title: level.label,
          detail: level.detail,
          selected: level == d.level,
          onTap: () => setState(() => d.level = level),
        ),
      if (d.level != null) ...[
        const SizedBox(height: 8),
        OpenRow(
          title: 'Je connais mon maintien',
          detail: d.maintenance == null
              ? 'Après plusieurs semaines de suivi, par exemple'
              : '${kcalLabel(d.maintenance!)} par jour, sport compris',
          selected: d.maintenance != null,
          onTap: () async {
            final choice = await askMaintenance(
              context,
              current: d.maintenance,
              estimate: d.preview().calculation.formulaMaintenanceKcal,
            );
            if (choice == null || !mounted) return;
            setState(() => d.maintenance = choice.value);
          },
        ),
      ],
    ],
  );

  Widget _sport(GoalDraft d) => _page(
    'Ton sport',
    step: 3,
    action: d.sport.isEmpty ? 'Continuer sans sport' : 'Continuer',
    onAction: () => _next(_Step.type),
    [
      SportEditor(
        sport: d.sport,
        dailyKcal: d.preview().calculation.averageDailyExerciseCaloriesKcal,
        onChanged: (sport) => setState(() => d.sport = sport),
      ),
    ],
  );

  Widget _type(GoalDraft d) {
    final block = d.block;
    if (block != null && d.type == GoalType.cut) {
      d.choose(GoalType.maintenance);
    }
    final pregnant = block == WeightLossBlock.pregnancy;
    final text = _targetWeight.text.trim();
    final problem = d.type == null || d.type == GoalType.maintenance
        ? null
        : text.isNotEmpty && d.targetWeight == null
        ? 'Vérifie ce poids.'
        : d.targetWeightProblem;
    return _page(
      'Ton objectif',
      step: 4,
      action: d.type == null ? 'Choisis un objectif' : 'Continuer',
      onAction: d.type == null || problem != null
          ? null
          : () => _next(
              d.type == GoalType.maintenance ? _Step.result : _Step.pace,
            ),
      [
        switch (block) {
          null => const SizedBox.shrink(),
          WeightLossBlock.pregnancy => const Note(
            'Tes besoins augmentent, et Makros ne compte pas ce supplément : '
            'sa cible est un minimum, pas une limite. Mange plus si tu as '
            'faim.',
            lead: pregnancyAdvice,
          ),
          WeightLossBlock.underweight => const Note(
            'Ton poids est bas pour ta taille : Makros ne propose pas d’en '
            'perdre. Un médecin ou un diététicien peut t’aider.',
          ),
        },
        for (final type in _types)
          _TypeCard(
            type: type,
            title: pregnant && type == GoalType.maintenance
                ? 'Couvrir mes besoins'
                : type.label,
            detail: pregnant && type == GoalType.maintenance
                ? 'Sans chercher à perdre de poids'
                : type.detail,
            selected: type == d.type,
            onTap: type == GoalType.cut && block != null
                ? null
                : () => setState(() {
                    if (d.type == type) return;
                    d.choose(type);
                    _targetWeight.clear();
                    _customPace = false;
                  }),
          ),
        if (d.type != null && d.type != GoalType.maintenance) ...[
          const SizedBox(height: 8),
          LabeledField(
            label: 'Poids visé, en kg (facultatif)',
            controller: _targetWeight,
            decimal: true,
            onChanged: (text) =>
                setState(() => d.targetWeight = parseNumber(text)),
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(problem, style: body(14, weight: 700)),
              ),
            ),
          const SizedBox(height: 8),
          const Say.small(
            'Un repère pour suivre ta progression. Il ne change pas tes '
            'calories.',
          ),
        ],
      ],
    );
  }

  static const _types = [GoalType.cut, GoalType.maintenance, GoalType.bulk];

  /// « 1 820 kcal par jour, environ 300 g perdus par semaine ».
  static String _effect(GoalDraft d, double percent) {
    final c = d.preview(percent: percent).calculation;
    final cut = d.type == GoalType.cut;
    final weekly = (c.targetCaloriesKcal - c.maintenanceCaloriesKcal) * 7;
    final text = '${kcalLabel(c.targetCaloriesKcal)} par jour';
    if (cut && weekly > -70) return '$text, au minimum : pas de perte';
    final grams = (weekly.abs() / kcalPerKgBodyMass * 20).round() * 50;
    return '$text, environ ${formatNumber(grams < 50 ? 50 : grams.toDouble())} '
        'g ${cut ? 'perdus' : 'pris'} par semaine'
        '${c.floorApplied ? ', limité au minimum' : ''}';
  }

  Widget _pace(GoalDraft d) {
    final type = d.type!;
    final cut = type == GoalType.cut;
    return _page(
      'Ton rythme',
      step: 5,
      action: 'Voir mon objectif',
      onAction: () => _next(_Step.result),
      [
        for (final (label, percent) in type.paces)
          ChoiceRow(
            title:
                '$label'
                '${percent == type.defaultPace ? ', conseillé' : ''}',
            detail: _effect(d, percent),
            selected: !_customPace && percent == d.percent,
            onTap: () => setState(() {
              _customPace = false;
              d.percent = percent;
            }),
          ),
        ChoiceRow(
          title: 'Autre',
          detail:
              'Choisir le pourcentage, ${formatNumber(type.maximumPace)} % '
              'au plus',
          selected: _customPace,
          onTap: () => setState(() => _customPace = true),
        ),
        if (_customPace) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '${formatNumber(d.percent)} % ${type.direction} que tes besoins',
              style: body(14, weight: 700),
            ),
          ),
          Slider(
            value: d.percent,
            min: 1,
            max: type.maximumPace,
            divisions: type.maximumPace.round() - 1,
            semanticFormatterCallback: (v) => '${v.round()} %',
            onChanged: (v) => setState(() => d.percent = v.roundToDouble()),
          ),
          Say(_effect(d, d.percent)),
        ],
        const SizedBox(height: 6),
        if (d.preview().calculation.floorApplied)
          const Note(
            'Ce rythme passerait sous le minimum conseillé pour toi. Makros '
            's’arrête à ce minimum : aller plus vite fatigue et fait perdre '
            'du muscle.',
          ),
        Say.small(
          '${cut ? 'Plus lent, c’est plus facile à tenir et tu gardes mieux '
                    'ton muscle.' : 'Plus vite, c’est surtout du gras en plus. Le muscle se '
                    'construit avec l’entraînement et le temps.'} Ton poids '
          'varie naturellement d’un jour à l’autre : ce sont des moyennes.',
        ),
      ],
    );
  }

  Widget _result(GoalDraft d) {
    final preview = d.preview();
    final c = preview.calculation;
    final day = preview.tomorrow;
    final protein = day.proteinGrams;
    final fat = day.fatGrams;
    final difference =
        round10(c.targetCaloriesKcal) - round10(c.maintenanceCaloriesKcal);
    final feasible =
        preview.planning.isFeasible && protein != null && fat != null;
    return _page(
      'Ton objectif',
      action: 'Choisir cet objectif',
      onAction: !feasible || _busy ? null : () => _save(d, preview),
      [
        ToneCard(
          tone: CardTone.blanc,
          padding: const EdgeInsets.fromLTRB(10, 22, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Par jour, en moyenne', style: body(16)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatNumber(round10(c.targetCaloriesKcal)),
                          style: display(72, tracking: -.045, height: 1.05),
                        ),
                      ),
                      Text('kcal', style: body(16)),
                    ],
                  ),
                ),
              ),
              if (feasible) ...[
                const SizedBox(height: 16),
                MacroBands(
                  carbs: (c.targetCaloriesKcal - 4 * protein - 9 * fat) / 4,
                  protein: protein,
                  fat: fat,
                ),
              ],
            ],
          ),
        ),
        if (!feasible) ...[
          const SizedBox(height: 10),
          const Note(
            'Cette cible ne couvre pas tes protéines et tes lipides. Reviens '
            'en arrière et choisis un rythme plus doux.',
          ),
        ],
        if (c.weeklyExerciseCaloriesKcal > 0 && d.profile.variesWithSport) ...[
          const PartTitle('Jour par jour'),
          WeekBars(preview.planning.days),
          const Say(
            'Tes protéines et tes lipides ne changent pas. Les jours de '
            'sport, tu manges plus de glucides.',
          ),
        ],
        const PartTitle('D’où vient ce chiffre'),
        CalculationTable([
          ...maintenanceRows(c, known: d.maintenance),
          (d.type!.label, signedKcal(difference)),
        ]),
        if (c.floorApplied)
          const Note('Makros a relevé ta cible au minimum conseillé pour toi.'),
        const SizedBox(height: 4),
        const Say(
          'C’est un point de départ : deux personnes du même poids peuvent '
          'avoir des besoins très différents. Après quatre semaines de repas '
          'et de pesées, Makros corrige avec tes vrais chiffres.',
        ),
        TextLink(
          'D’où viennent ces calculs ?',
          onTap: () => openSources(context),
        ),
      ],
    );
  }

  Future<void> _save(GoalDraft d, TargetPreview preview) async {
    final service = ref.read(goalServiceProvider);
    final goal = d.goal(id: newUuid());
    final current = d.state.averageKcal;
    final to = preview.calculation.targetCaloriesKcal;
    NutritionTransition? steps;
    if (widget.change && current != null) {
      steps = service.steps(
        goalId: goal.id,
        currentKcal: current,
        newKcal: to,
        today: d.state.today,
      );
      if (steps != null) {
        final bySteps = await askSteps(context, from: current, to: to);
        if (bySteps == null || !mounted) return;
        if (!bySteps) steps = null;
      }
    }
    setState(() => _busy = true);
    final done = await attempt(
      context,
      () => service.setGoal(
        goal,
        profile: d.profile,
        weightKg: d.newWeight,
        sport: widget.change ? null : d.sport,
        transition: steps,
        today: d.state.today,
      ),
      aboveButton: true,
    );
    if (!mounted) return;
    if (done == null) return setState(() => _busy = false);
    Navigator.pop(
      context,
      steps != null
          ? 'Premier palier demain : ${kcalLabel(steps.startingCalories)}'
          : widget.change
          ? 'Nouvel objectif dès demain'
          : 'Objectif enregistré',
    );
  }
}

const pregnancyAdvice = 'Fais-toi suivre pour ton alimentation.';

/// « + 220 kcal », « − 310 kcal », « 0 kcal ».
String signedKcal(double kcal) =>
    '${kcal > 0
        ? '+ '
        : kcal < 0
        ? '− '
        : ''}${kcalLabel(kcal.abs())}';

/// Lignes qui mènent au maintien ; leur somme tombe juste une fois arrondie.
List<(String, String)> maintenanceRows(
  NutritionCalculationResult c, {
  required double? known,
}) {
  final rest = round10(c.restingEnergyExpenditureKcal);
  final sport = round10(c.averageDailyExerciseCaloriesKcal);
  final estimate = round10(known ?? c.formulaMaintenanceKcal);
  final correction = round10(c.maintenanceCaloriesKcal) - estimate;
  return [
    if (known != null)
      ('Ton maintien, indiqué par toi', kcalLabel(known))
    else ...[
      ('Ton corps au repos', kcalLabel(rest)),
      ('Ta journée, hors sport', signedKcal(estimate - sport - rest)),
      ('Ton sport, en moyenne', signedKcal(sport)),
    ],
    if (correction != 0)
      ('Correction avec tes repas et tes pesées', signedKcal(correction)),
    if (known == null || correction != 0)
      (
        correction == 0 ? 'Ton maintien, estimé' : 'Ton maintien, corrigé',
        kcalLabel(c.maintenanceCaloriesKcal),
      ),
  ];
}

/// Grande carte d'annonce.
class _Statement extends StatelessWidget {
  const _Statement({
    required this.tone,
    required this.title,
    required this.text,
  });

  final CardTone tone;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => ToneCard(
    tone: tone,
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Semantics(header: true, child: Text(title, style: display(22))),
        Text(text, style: body(16)),
      ],
    ),
  );
}

/// Moins de 18 ans : pas d'objectif chiffré.
class UnderagePage extends StatelessWidget {
  const UnderagePage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => PageFrame(
    title: 'Avant 18 ans',
    back: true,
    action: FilledButton(
      onPressed: onDone,
      child: const Text('Retour à l’accueil'),
    ),
    children: [
      const _Statement(
        tone: CardTone.sauge,
        title: 'Ton corps grandit encore',
        text:
            'Les formules de Makros sont faites pour les adultes. Elles '
            'pourraient te proposer trop peu à manger.',
      ),
      const SizedBox(height: 16),
      const Say(
        'Tu peux noter tes repas, chercher des aliments et préparer ta '
        'semaine. Pour un objectif, parles-en à un médecin, à l’infirmier ou '
        'l’infirmière scolaire, ou à un diététicien.',
        size: 16,
      ),
    ],
  );
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.type,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final GoalType type;
  final String title;
  final String detail;
  final bool selected;

  /// Null : choix impossible.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        enabled: onTap != null,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: ToneCard(
            tone: type.tone,
            radius: 26,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(26),
              child: Container(
                constraints: const BoxConstraints(minHeight: 92),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                decoration: selected
                    ? BoxDecoration(
                        border: Border.all(color: Palette.encre, width: 3),
                        borderRadius: BorderRadius.circular(26),
                      )
                    : null,
                child: Row(
                  spacing: 14,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: display(20)),
                          const SizedBox(height: 2),
                          Text(detail),
                        ],
                      ),
                    ),
                    RadioMark(selected),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
