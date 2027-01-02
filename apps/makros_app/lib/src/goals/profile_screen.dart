import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/list_box.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'goal_draft.dart';
import 'goal_flow.dart';
import 'goal_sheets.dart';
import 'goal_text.dart';
import 'goal_widgets.dart';
import 'profile_state.dart';
import 'sport_editor.dart';

/// Objectif en cours et informations du calcul, toutes modifiables.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, required this.onStopped});

  /// Plus d'objectif : rien à montrer ici.
  final VoidCallback onStopped;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  GoalService get _service => ref.read(goalServiceProvider);

  void _say(String text) => showInfo(ScaffoldMessenger.of(context), text);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileStateProvider);
    final value = state.value;
    final profile = value?.profile;
    final goal = value?.goal;
    return PageFrame(
      title: 'Profil et objectifs',
      children: profile == null || goal == null || value?.weight == null
          ? [
              LoadState(
                failed: state.hasError,
                onRetry: () => ref.invalidate(profileStateProvider),
              ),
            ]
          : _content(value!, profile, goal),
    );
  }

  List<Widget> _content(ProfileState s, UserProfile profile, UserGoal goal) {
    final calculation = s.previewer
        .preview(profile: profile, goal: goal)
        .calculation;
    return [
      if (profile.pregnantOrBreastfeeding)
        const Note(
          'Ta cible est un minimum, pas une limite : tes besoins augmentent.',
          lead: pregnancyAdvice,
        ),
      _goalCard(s, profile, goal),
      const SizedBox(height: 14),
      _youCard(s, profile, goal, calculation),
      const SizedBox(height: 6),
      TextLink(
        'D’où viennent ces calculs ?',
        onTap: () => openSources(context),
      ),
      const SizedBox(height: 4),
      OutlinedButton(
        onPressed: () => _stop(s),
        child: const Text('Arrêter mon objectif'),
      ),
      const SizedBox(height: 14),
      const Say.small('Makros donne des estimations, pas un avis médical.'),
      TextLink('Relire l’avertissement', onTap: () => openDisclaimer(context)),
    ];
  }

  Widget _goalCard(ProfileState s, UserProfile profile, UserGoal goal) {
    final kcal = s.averageKcal;
    final macros = s.upcoming.firstOrNull?.target;
    final percent = goal.calorieAdjustmentPercentage ?? goal.type.defaultPace;
    final target = goal.targetWeight;
    // Semaine complète la plus proche, pour comparer sport et repos.
    final week = s.upcoming.take(7);
    final active = [
      for (final t in week)
        if (t.exerciseCaloriesKcal > 0) t.caloriesKcal,
    ];
    final rest = [
      for (final t in week)
        if (t.exerciseCaloriesKcal == 0) t.caloriesKcal,
    ];
    return ToneCard(
      tone: goal.type.tone,
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    profile.pregnantOrBreastfeeding &&
                            goal.type == GoalType.maintenance
                        ? 'Couvrir mes besoins'
                        : goal.type.label,
                    style: display(22),
                  ),
                ),
                const SizedBox(height: 8),
                if (kcal != null)
                  MergeSemantics(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 8,
                      children: [
                        Text(
                          formatNumber(round10(kcal)),
                          style: display(44, tracking: -.04),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            'kcal par jour',
                            style: body(15, weight: 600),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  '${goal.type == GoalType.maintenance ? 'Autant que tes '
                            'besoins' : '${formatNumber(percent)} % '
                            '${goal.type.direction} que tes besoins'}'
                  '${target == null ? '' : '. Poids visé : '
                            '${formatInput(target)} kg'}',
                ),
                if (s.previewer.transition case final steps?)
                  Text(
                    'Par paliers, jusqu’à ${kcalLabel(steps.targetCalories)}',
                  ),
              ],
            ),
          ),
          if (kcal != null && macros != null)
            OpenRow(
              title: 'Répartition',
              detail:
                  '${formatNumber((kcal - 4 * macros.protein - 9 * macros.fat) / 4)}'
                  ' g de glucides, ${formatNumber(macros.protein)} g de '
                  'protéines, ${formatNumber(macros.fat)} g de lipides',
              onTap: () => _macros(s, goal, kcal),
            ),
          if (s.sport.isNotEmpty)
            SwitchRow(
              title: 'Plus les jours de sport',
              detail: !profile.variesWithSport
                  ? 'La même cible tous les jours'
                  : active.isEmpty || rest.isEmpty
                  ? 'Plus de glucides quand tu bouges'
                  : '${kcalLabel(_mean(active))} avec sport, '
                        '${formatNumber(round10(_mean(rest)))} sans',
              value: profile.variesWithSport,
              onChanged: (varies) => _run(
                'Enregistré, dès demain',
                () => _service.setVariesWithSport(
                  profile,
                  varies: varies,
                  today: s.today,
                ),
              ),
            ),
          const SizedBox(height: 4),
          OutlinedButton(
            onPressed: () async {
              final message = await openGoalFlow(context, change: true);
              if (message != null && mounted) _say(message);
            },
            child: const Text('Changer d’objectif'),
          ),
        ],
      ),
    );
  }

  static double _mean(List<double> values) =>
      values.reduce((a, b) => a + b) / values.length;

  Widget _youCard(
    ProfileState s,
    UserProfile profile,
    UserGoal goal,
    NutritionCalculationResult calculation,
  ) {
    final weight = s.weight!;
    final sessions = s.sport.fold(0, (t, x) => t + x.weekdays.length);
    final minutes = s.sport.fold(0, (t, x) => t + x.weeklyMinutes);
    return Container(
      // Plus claire que le fond, sans se confondre avec ses lignes.
      decoration: BoxDecoration(
        color: Palette.blanc.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(30),
      ),
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Semantics(
              header: true,
              child: Text('Toi', style: display(22)),
            ),
          ),
          OpenRow(
            title: 'Poids',
            detail: 'Pesée du ${dateLabel(civilDay(weight.measuredAt))}',
            value: '${formatInput(weight.weight)} kg',
            onTap: () => _enterNumber(
              s,
              title: 'Ton poids aujourd’hui',
              label: 'Poids, en kg',
              initial: weight.weight,
              problem: weightProblem,
              edit: (v) => _service.edit(s.userId, weightKg: v, today: s.today),
            ),
          ),
          OpenRow(
            title: 'Taille',
            value: '${formatInput(profile.height)} cm',
            onTap: () => _enterNumber(
              s,
              title: 'Ta taille',
              label: 'Taille, en cm',
              initial: profile.height,
              problem: heightProblem,
              edit: (v) => _editProfile(s, profile.copyWith(height: v)),
            ),
          ),
          OpenRow(
            title: 'Date de naissance',
            value: shortDate(profile.birthDate),
            onTap: () async {
              final date = await enterValue<DateTime>(
                context,
                title: 'Ta date de naissance',
                initial: shortDate(profile.birthDate),
                parse: parseShortDate,
                problem: (value) => birthDateProblem(value, s.today),
                field: (controller, validator) => DateField(
                  label: 'Date de naissance',
                  controller: controller,
                  validator: validator,
                ),
              );
              if (date == null) return;
              await _edit(
                s,
                () => _editProfile(s, profile.copyWith(birthDate: date)),
              );
            },
          ),
          OpenRow(
            title: 'Sexe de la formule',
            value: profile.gender.label,
            onTap: () => _choose(
              s,
              title: 'Sexe utilisé par la formule',
              selected: profile.gender,
              options: [
                for (final g in [Gender.female, Gender.male])
                  (g, g.label, null),
              ],
              apply: (gender) => profile.copyWith(
                gender: gender,
                pregnantOrBreastfeeding:
                    gender == Gender.female && profile.pregnantOrBreastfeeding,
              ),
            ),
          ),
          if (profile.gender == Gender.female)
            OpenRow(
              title: 'Enceinte ou j’allaite',
              value: profile.pregnantOrBreastfeeding ? 'Oui' : 'Non',
              onTap: () => _choose(
                s,
                title: 'Enceinte ou j’allaite',
                selected: profile.pregnantOrBreastfeeding,
                options: const [(true, 'Oui', null), (false, 'Non', null)],
                apply: (value) =>
                    profile.copyWith(pregnantOrBreastfeeding: value),
              ),
            ),
          OpenRow(
            title: 'Ta journée',
            detail: profile.activityLevel.label,
            onTap: () => _choose(
              s,
              title: 'Ta journée, hors sport',
              selected: profile.activityLevel,
              options: [
                for (final l in ActivityLevel.values) (l, l.label, l.detail),
              ],
              apply: (level) => profile.copyWith(activityLevel: level),
            ),
          ),
          OpenRow(
            title: 'Maintien',
            detail: calculation.maintenanceCorrectionKcal.abs() >= 5
                ? 'Corrigé avec tes repas et tes pesées'
                : profile.maintenanceKcal == null
                ? 'Estimé par Makros'
                : 'Indiqué par toi',
            value: kcalLabel(calculation.maintenanceCaloriesKcal),
            onTap: () async {
              final choice = await askMaintenance(
                context,
                current: profile.maintenanceKcal,
                estimate: calculation.formulaMaintenanceKcal,
              );
              if (choice == null) return;
              await _edit(
                s,
                () => _editProfile(
                  s,
                  profile.copyWith(
                    maintenanceKcal: SetField<double?>(choice.value),
                  ),
                ),
              );
            },
          ),
          OpenRow(
            title: 'Ton sport',
            detail: sessions == 0
                ? null
                : '$sessions séance${sessions > 1 ? 's' : ''} par semaine',
            value: sessions == 0 ? 'Aucun' : durationLabel(minutes),
            onTap: () => _sport(s, profile, goal),
          ),
        ],
      ),
    );
  }

  Future<ProfileEdit> _editProfile(ProfileState s, UserProfile profile) =>
      _service.edit(s.userId, profile: profile, today: s.today);

  Future<void> _enterNumber(
    ProfileState s, {
    required String title,
    required String label,
    required double initial,
    required String? Function(double? value) problem,
    required Future<ProfileEdit> Function(double value) edit,
  }) async {
    final value = await enterValue<double>(
      context,
      title: title,
      initial: formatInput(initial),
      parse: parseNumber,
      problem: problem,
      field: (controller, validator) => LabeledField(
        label: label,
        controller: controller,
        validator: validator,
        decimal: true,
      ),
    );
    if (value != null) await _edit(s, () => edit(value));
  }

  Future<void> _choose<T extends Object>(
    ProfileState s, {
    required String title,
    required T selected,
    required List<(T, String, String?)> options,
    required UserProfile Function(T value) apply,
  }) async {
    final value = await chooseOne<T>(
      context,
      title: title,
      selected: selected,
      options: options,
    );
    if (value == null || value == selected) return;
    await _edit(s, () => _editProfile(s, apply(value)));
  }

  Future<void> _sport(
    ProfileState s,
    UserProfile profile,
    UserGoal goal,
  ) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final sport = await Navigator.push<List<UsualSport>>(
      context,
      MaterialPageRoute(
        builder: (_) => SportScreen(
          initial: s.sport,
          dailyKcal: (sport) => s.previewer
              .preview(profile: profile, goal: goal, sport: sport)
              .calculation
              .averageDailyExerciseCaloriesKcal,
        ),
      ),
    );
    if (sport == null) return;
    await _edit(s, () => _service.edit(s.userId, sport: sport, today: s.today));
  }

  /// Enregistre, puis propose un recalcul s'il change la cible.
  Future<void> _edit(
    ProfileState s,
    Future<ProfileEdit> Function() action,
  ) async {
    if (!mounted) return;
    final result = await attempt(context, action);
    if (result == null || !mounted) return;
    switch (result) {
      case ProfileSaved():
        _say('Enregistré');
      case WeightLossStopped():
        _say('Perte de poids arrêtée : objectif passé au maintien');
      case ProfileUnderage():
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (context) => Scaffold(
              body: UnderagePage(onDone: () => Navigator.pop(context)),
            ),
          ),
        );
        if (mounted) widget.onStopped();
      case RecalculationSuggested(
        :final currentKcal,
        :final newKcal,
        :final keptUntil,
      ):
        final until = dateLabel(keptUntil);
        final recalculate = await confirm(
          context,
          title: 'Recalculer ton objectif ?',
          text:
              'La cible d’aujourd’hui ne bouge pas. Le changement commence '
              'demain. Si tu la gardes, elle reste la même jusqu’au $until.',
          highlight: KcalChange(from: currentKcal, to: newKcal),
          yes: 'Recalculer',
          no: 'Garder ${formatNumber(round10(currentKcal))}',
        );
        if (!mounted) return;
        if (!recalculate) {
          return _say('Enregistré, cible gardée jusqu’au $until');
        }
        await _run(
          'Nouvelle cible dès demain',
          () => _service.targets.recalculate(s.userId, today: s.today),
        );
    }
  }

  Future<void> _run(String done, Future<void> Function() action) async {
    final result = await attempt(context, () async {
      await action();
      return true;
    });
    if (result != null && mounted) _say(done);
  }

  Future<void> _macros(ProfileState s, UserGoal goal, double kcal) async {
    final choice = await openSheet<MacroChoice>(
      context,
      MacroSheet(
        goal: goal,
        averageKcal: kcal,
        referenceWeightKg: macroReferenceWeightKg(
          weightKg: s.previewer
              .preview(profile: s.profile!, goal: goal)
              .weightKg,
          heightCm: s.profile!.height,
        ),
      ),
    );
    if (choice == null || !mounted) return;
    await _run(
      'Répartition enregistrée, dès demain',
      () => _service.setMacros(s.userId, choice.value, today: s.today),
    );
  }

  Future<void> _stop(ProfileState s) async {
    final stop = await confirm(
      context,
      title: 'Arrêter ton objectif ?',
      text:
          'Tes repas et tes pesées restent. L’accueil n’affichera plus de '
          'cible à partir de demain.',
      yes: 'Arrêter',
      no: 'Le garder',
    );
    if (!stop || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final done = await attempt(context, () async {
      await _service.stop(s.userId, today: s.today);
      return true;
    });
    if (done == null) return;
    widget.onStopped();
    showInfo(messenger, 'Objectif arrêté', besideButton: true);
  }
}

/// Modifie la semaine habituelle ; rend la nouvelle, sans l'enregistrer.
class SportScreen extends StatefulWidget {
  const SportScreen({
    super.key,
    required this.initial,
    required this.dailyKcal,
  });

  final List<UsualSport> initial;
  final double Function(List<UsualSport> sport) dailyKcal;

  @override
  State<SportScreen> createState() => _SportScreenState();
}

class _SportScreenState extends State<SportScreen> {
  late var _sport = widget.initial;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      body: PageFrame(
        title: 'Ton sport',
        back: true,
        action: FilledButton(
          onPressed: () => Navigator.pop(context, _sport),
          child: const Text('Enregistrer'),
        ),
        children: [
          SportEditor(
            sport: _sport,
            dailyKcal: widget.dailyKcal(_sport),
            onChanged: (sport) => setState(() => _sport = sport),
          ),
        ],
      ),
    ),
  );
}
