import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'consent_service.dart';

/// Raison pour laquelle aucune cible n'a été recalculée.
/// [underage] : calculs réservés aux adultes (18 ans et plus).
/// [dietBreak] : transition non proposée pendant un diet break (la sèche
/// reprend à sa fin).
/// [disclaimerNotAccepted] : avertissement médical (version actuelle) pas
/// encore accepté.
enum TargetRecalculationSkip {
  disclaimerNotAccepted,
  noProfile,
  underage,
  noGoal,
  noWeight,
  dietBreak,
}

/// Cibles recalculées d'une semaine.
class WeekTargets {
  const WeekTargets({
    required this.weekStart,
    required this.planning,
    required this.report,
  });

  final DateTime weekStart;
  final NutritionPlanningResult planning;

  /// Jours enregistrés et jours figés (aujourd'hui déjà calculé, passés).
  final TargetSaveReport report;
}

class TargetRecalculation {
  const TargetRecalculation.skipped(TargetRecalculationSkip this.skipped)
    : weightKg = null,
      weeks = const [],
      transition = null,
      measured = null,
      maintenanceCorrectionKcal = 0;

  const TargetRecalculation({
    required double this.weightKg,
    required this.weeks,
    this.transition,
    this.measured,
    this.maintenanceCorrectionKcal = 0,
  }) : skipped = null;

  /// Dépense mesurée sur 28 jours (apport saisi et pente des pesées), ou
  /// null si les données manquent : le maintien reste alors estimé.
  final MeasuredExpenditure? measured;

  /// Écart demandé entre dépense mesurée et maintien estimé (le moteur le
  /// borne à ±15 %).
  final double maintenanceCorrectionKcal;

  final TargetRecalculationSkip? skipped;

  /// Poids utilisé : tendance des pesées, sinon dernière pesée.
  final double? weightKg;
  final List<WeekTargets> weeks;

  /// Transition appliquée (en écart à la cible de chaque semaine), ou null.
  final NutritionTransition? transition;

  bool get done => skipped == null;
}

/// Transition proposée (GOAL-05), à confirmer avant
/// [TargetService.startTransition].
class TransitionProposal {
  const TransitionProposal.skipped(TargetRecalculationSkip this.skipped)
    : targetCalories = null,
      start = null,
      transition = null;

  const TransitionProposal({
    required double this.targetCalories,
    required this.start,
    required this.transition,
  }) : skipped = null;

  final TargetRecalculationSkip? skipped;

  /// Cible calorique moyenne visée (avant redistribution sportive).
  final double? targetCalories;

  /// Point de départ ; null sans repas saisis ni ancienne cible.
  final TransitionStartingPoint? start;

  /// Null si rien à proposer : écart sous 200 kcal ou départ inconnu.
  final NutritionTransition? transition;

  /// Transition vers moins de calories : facultative, la nouvelle cible peut
  /// s'appliquer directement (décision du 20 décembre 2026). Pour remonter
  /// après une sèche, la transition est recommandée.
  bool get lowering {
    final t = transition;
    return t != null && t.targetCalories < t.startingCalories;
  }
}

/// Diet break à proposer après un constat de stagnation en sèche, à
/// confirmer avant [TargetService.startDietBreak].
class DietBreakProposal {
  const DietBreakProposal({
    required this.finding,
    required this.startDate,
    required this.endDate,
  });

  /// Constat à montrer : période, évolution du poids, nombre de pesées.
  final StallFinding finding;

  /// Premier jour au maintien (demain) ; [endDate] : retour à la sèche.
  final DateTime startDate;
  final DateTime endDate;
}

/// Calcul à montrer avant d'enregistrer.
class TargetPreview {
  const TargetPreview({
    required this.planning,
    required this.tomorrow,
    required this.weightKg,
  });

  /// Semaine de demain.
  final NutritionPlanningResult planning;

  /// Demain : premier jour où un changement s'applique.
  final DailyNutritionTarget tomorrow;
  final double weightKg;

  NutritionCalculationResult get calculation => planning.calculation;

  /// Calories par jour en moyenne, dès demain.
  double get averageKcal => tomorrow.referenceCaloriesKcal;
}

/// Calcule des cibles sans rien enregistrer, comme le ferait
/// [TargetService.recalculate] après l'enregistrement. À relire après une
/// écriture.
class TargetPreviewer {
  const TargetPreviewer._({
    required TargetService service,
    required DateTime today,
    required _Window window,
    required List<WeightHistory> weights,
    required List<PlannedActiveDay> weekDays,
    required this.transition,
  }) : _service = service,
       _today = today,
       _window = window,
       _weights = weights,
       _weekDays = weekDays;

  final TargetService _service;
  final DateTime _today;
  final _Window _window;
  final List<WeightHistory> _weights;

  /// Séances enregistrées de la semaine de demain.
  final List<PlannedActiveDay> _weekDays;

  /// Transition en cours de l'objectif actif.
  final NutritionTransition? transition;

  /// Semaine habituelle enregistrée.
  List<UsualSport> get sport => usualSportsOf(_weekDays);

  /// [weightKg] : pesée d'aujourd'hui pas encore enregistrée ; [sport] :
  /// semaine habituelle pas encore enregistrée. Il faut au moins une pesée.
  TargetPreview preview({
    required UserProfile profile,
    required UserGoal goal,
    double? weightKg,
    List<UsualSport>? sport,
  }) {
    final tomorrow = _today.add(const Duration(days: 1));
    final monday = TargetService.mondayOf(tomorrow);
    var id = 0;
    final days = sport == null
        ? _weekDays
        : usualWeekDays(
            sport,
            weekStart: monday,
            weekPlanId: 'preview',
            newId: () => 'preview-${id++}',
          );
    final weight = _service._trendWeight(
      profile.userId,
      weightKg == null
          ? _weights
          : withWeighIn(
              _weights,
              weightKg,
              userId: profile.userId,
              day: _today,
              newId: () => 'preview',
            ).all,
      _today,
    );
    final (_, correction) = _window.correction(
      _service.planner.calculator,
      profile: profile,
      goal: goal,
      weightKg: weight,
      usualDays: days,
      replacesCurrentWeek: sport != null,
    );
    final planning = _service.planner.planWeek(
      weekStart: monday,
      profile: profile,
      goal: goal,
      currentWeightKg: weight,
      plannedDays: days,
      transition: transition?.userGoalId == goal.id ? transition : null,
      referenceDate: _today.isBefore(monday) ? null : _today,
      maintenanceCorrectionKcal: correction,
    );
    return TargetPreview(
      planning: planning,
      tomorrow: planning.days.firstWhere((d) => d.date == tomorrow),
      weightKg: weight,
    );
  }
}

/// Ajoute la pesée du jour [day], ou remplace celle déjà saisie ce jour-là.
({WeightHistory entry, List<WeightHistory> all}) withWeighIn(
  List<WeightHistory> weights,
  double kg, {
  required String userId,
  required DateTime day,
  required String Function() newId,
}) {
  final date = civilDay(day);
  final previous = weights
      .where((w) => civilDay(w.measuredAt) == date)
      .lastOrNull;
  final entry = WeightHistory(
    id: previous?.id ?? newId(),
    userId: userId,
    weight: kg,
    measuredAt: date,
  );
  return (
    entry: entry,
    all: [
      for (final w in weights)
        if (w.id != entry.id) w,
      entry,
    ],
  );
}

/// Données des 28 derniers jours pour corriger le maintien.
class _Window {
  const _Window({
    required this.today,
    required this.weeks,
    required this.meals,
    required this.weights,
  });

  final DateTime today;

  /// Jours de chaque semaine dans la fenêtre et séances prévues ; null si
  /// aucun planning n'existait encore.
  final List<({DateTime monday, int days, List<PlannedActiveDay>? planned})>
  weeks;
  final List<Meal> meals;
  final List<WeightHistory> weights;

  static DateTime start(DateTime today) =>
      today.subtract(const Duration(days: expenditureWindowDays));

  /// Dépense mesurée et écart avec le maintien prévu sur la même période.
  /// [usualDays] : séances d'une semaine sans planning connu. Sans données
  /// suffisantes : (null, 0).
  (MeasuredExpenditure?, double) correction(
    NutritionCalculatorService calculator, {
    required UserProfile profile,
    required UserGoal goal,
    required double weightKg,
    required List<PlannedActiveDay> usualDays,
    bool replacesCurrentWeek = false,
  }) {
    // Diet break dans la période : la pente des pesées reflète surtout de
    // l'eau, le maintien reste estimé.
    if (dietBreakDistortsWeights(goal, start(today), today)) return (null, 0);
    final current = TargetService.mondayOf(today);
    var estimated = 0.0;
    var counted = 0;
    for (final week in weeks) {
      final replaced = replacesCurrentWeek && week.monday == current;
      estimated +=
          week.days *
          calculator
              .calculate(
                profile: profile,
                goal: goal,
                currentWeightKg: weightKg,
                plannedDays: replaced ? usualDays : week.planned ?? usualDays,
                referenceDate: today,
              )
              .maintenanceCaloriesKcal;
      counted += week.days;
    }
    if (counted == 0) return (null, 0);
    estimated /= counted;
    final measured = measureExpenditure(
      meals: meals,
      weights: weights,
      today: today,
      minimumDayCalories: estimated * completeDayShare,
    );
    if (measured == null) return (null, 0);
    return (measured, measured.kcalPerDay - estimated);
  }
}

typedef _Inputs = ({UserProfile profile, UserGoal goal, double weightKg});

/// Recalcul des cibles des jours à venir (F2, décisions du 20 décembre
/// 2026). Automatique après un changement du planning sportif ; proposé
/// puis confirmé après un changement de profil ou de poids
/// ([shouldSuggestRecalculation], `ProfileService.updateProfile`).
///
/// Aujourd'hui (s'il a déjà une cible) et les jours passés ne changent
/// jamais ([DailyTargetFreezePolicy], appliquée par le dépôt).
class TargetService {
  TargetService({
    required this.profiles,
    required this.measurements,
    required this.weeks,
    required this.targets,
    required this.transitions,
    required this.meals,
    required this.consents,
    required this.newId,
    this.clock = systemClock,
    this.planner = const NutritionPlanningService(),
    this.weightProgress = const WeightProgressService(),
    this.transitionService = const NutritionTransitionService(),
  });

  final ProfileRepository profiles;
  final MeasurementRepository measurements;
  final WeekPlanRepository weeks;
  final DailyTargetRepository targets;
  final TransitionRepository transitions;
  final MealRepository meals;
  final ConsentRepository consents;
  final String Function() newId;
  final Clock clock;
  final NutritionPlanningService planner;
  final WeightProgressService weightProgress;
  final NutritionTransitionService transitionService;

  /// Semaines recalculées : la semaine en cours et la suivante.
  static const recalculatedWeeks = 2;

  /// Recalcule la semaine en cours et la suivante, avec ou sans planning
  /// sportif (une semaine sans planning répète la dernière). [today] : jour local.
  Future<TargetRecalculation> recalculate(
    String userId, {
    required DateTime today,
  }) {
    final monday = mondayOf(today);
    return _run(userId, today, [
      for (var i = 0; i < recalculatedWeeks; i++)
        monday.add(Duration(days: 7 * i)),
    ]);
  }

  /// Recalcule la semaine de [week] (après une modification de son
  /// planning). Une semaine terminée n'est pas recalculée.
  Future<TargetRecalculation> recalculateWeek(
    String userId, {
    required DateTime week,
    required DateTime today,
  }) {
    final monday = mondayOf(week);
    final ended = monday.add(const Duration(days: 6)).isBefore(civilDay(today));
    return _run(userId, today, [if (!ended) monday]);
  }

  /// Calcule les cibles manquantes de la semaine en cours et de la suivante,
  /// quand le temps passe. Les semaines déjà complètes ne changent pas.
  Future<void> extend(String userId, {required DateTime today}) async {
    final day = civilDay(today);
    for (var i = 0; i < recalculatedWeeks; i++) {
      final monday = mondayOf(day).add(Duration(days: 7 * i));
      final from = monday.isBefore(day) ? day : monday;
      final sunday = monday.add(const Duration(days: 6));
      final known = await targets.targetsBetween(userId, from, sunday);
      if (known.length > sunday.difference(from).inDays) continue;
      final result = await recalculateWeek(userId, week: monday, today: day);
      if (!result.done) return;
    }
  }

  /// Aperçu des cibles pour un profil, un objectif, une pesée ou une semaine
  /// de sport pas encore enregistrés.
  Future<TargetPreviewer> previewer(
    String userId, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final goal = (await profiles.activeGoal(userId, day))?.value;
    final tomorrow = day.add(const Duration(days: 1));
    return TargetPreviewer._(
      service: this,
      today: day,
      window: await _window(userId, day),
      weights: await measurements.weights(userId),
      weekDays: (await _week(userId, mondayOf(tomorrow))).days ?? const [],
      transition: goal == null ? null : await _activeTransition(goal, day),
    );
  }

  /// Vrai si la tendance des pesées s'écarte assez du poids utilisé pour
  /// les cibles en cours (seuil de `WeightProgressConfig`).
  Future<bool> shouldSuggestRecalculation(
    String userId, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final recent = await targets.targetsBetween(
      userId,
      day.subtract(const Duration(days: 13)),
      day.add(const Duration(days: 13)),
    );
    final used = recent.where((t) => t.weightKg != null).lastOrNull?.weightKg;
    if (used == null) return false;
    final weights = await measurements.weights(userId);
    if (weights.isEmpty) return false;
    return weightProgress
        .analyze(
          userId: userId,
          measurements: weights,
          referenceWeightKg: used,
          asOf: today,
        )
        .shouldSuggestRecalculation;
  }

  /// Transition à proposer vers la cible calorique actuelle (GOAL-05) :
  /// départ = apport réel moyen, sinon ancienne cible ; paliers de
  /// 100 kcal par semaine dès demain ; aucune sous 200 kcal d'écart.
  Future<TransitionProposal> proposeTransition(
    String userId, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final (skip, inputs) = await _load(userId, day);
    if (skip != null) return TransitionProposal.skipped(skip);
    final (:profile, :goal, :weightKg) = inputs!;
    if (goal.isDietBreakDay(day) ||
        goal.isDietBreakDay(day.add(const Duration(days: 1)))) {
      return const TransitionProposal.skipped(
        TargetRecalculationSkip.dietBreak,
      );
    }
    final days = (await _week(userId, mondayOf(day))).days ?? const [];
    final (_, correction) = await _correction(userId, day, inputs);
    final calculation = planner.calculator.calculate(
      profile: profile,
      goal: goal,
      currentWeightKg: weightKg,
      plannedDays: days,
      referenceDate: day,
      maintenanceCorrectionKcal: correction,
    );
    final target = calculation.targetCaloriesKcal;
    final previous = (await targets.targetsBetween(
      userId,
      day.subtract(const Duration(days: 7)),
      day,
    )).lastOrNull;
    final start = transitionStartingPoint(
      meals: await meals.mealsBetween(
        userId,
        day.subtract(const Duration(days: intakeLookbackDays)),
        day.subtract(const Duration(days: 1)),
      ),
      today: day,
      previousTargetCalories: previous?.referenceCaloriesKcal,
      targetCalories: target,
      minimumCalories: calculation.minimumCaloriesKcal,
    );
    return TransitionProposal(
      targetCalories: target,
      start: start,
      transition: start == null
          ? null
          : transitionBetween(
              id: newId(),
              goalId: goal.id,
              startingCalories: start.calories,
              targetCalories: target,
              startDate: day.add(const Duration(days: 1)),
            ),
    );
  }

  /// Démarre [transition] (après confirmation) : les transitions encore
  /// actives de l'objectif sont annulées à partir de demain, puis les cibles
  /// sont recalculées.
  Future<TargetRecalculation> startTransition(
    String userId,
    NutritionTransition transition, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final tomorrow = day.add(const Duration(days: 1));
    for (final t in await transitions.forGoal(transition.userGoalId)) {
      if (t.id == transition.id) continue;
      final status = transitionService
          .calculateProgress(transition: t, date: tomorrow)
          .status;
      if (status == NutritionTransitionStatus.pending ||
          status == NutritionTransitionStatus.inProgress) {
        await transitions.saveTransition(
          NutritionTransition(
            id: t.id,
            userGoalId: t.userGoalId,
            startingCalories: t.startingCalories,
            targetCalories: t.targetCalories,
            stepCalories: t.stepCalories,
            stepDurationDays: t.stepDurationDays,
            startDate: t.startDate,
            status: NutritionTransitionStatus.cancelled,
            cancelledAt: tomorrow,
          ),
        );
      }
    }
    await transitions.saveTransition(transition);
    return recalculate(userId, today: day);
  }

  /// Constat de stagnation en sèche (3 semaines, [detectCutStall]) et diet
  /// break proposé dès demain, ou null. Rien en grossesse ou allaitement
  /// (aucun déficit, donc rien à suspendre).
  Future<DietBreakProposal?> proposeDietBreak(
    String userId, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final (skip, inputs) = await _load(userId, day);
    if (skip != null) return null;
    final (:profile, :goal, weightKg: _) = inputs!;
    if (profile.pregnantOrBreastfeeding) return null;
    final finding = detectCutStall(
      goal: goal,
      weights: await measurements.weights(userId),
      today: day,
    );
    if (finding == null) return null;
    final start = day.add(const Duration(days: 1));
    final end = start.add(const Duration(days: dietBreakDurationDays));
    // Pas de diet break qui dépasserait la fin de la sèche (dernier jour
    // du diet break : la veille de [end]).
    final goalEnd = goal.endDate;
    if (goalEnd != null &&
        civilDay(goalEnd).isBefore(end.subtract(const Duration(days: 1)))) {
      return null;
    }
    return DietBreakProposal(finding: finding, startDate: start, endDate: end);
  }

  /// Démarre le diet break proposé (après confirmation) : 10 jours au
  /// maintien dès demain, puis recalcul des cibles. [StateError] si aucun
  /// diet break n'est proposable aujourd'hui.
  Future<TargetRecalculation> startDietBreak(
    String userId, {
    required DateTime today,
  }) async {
    final day = civilDay(today);
    final proposal = await proposeDietBreak(userId, today: day);
    if (proposal == null) {
      throw StateError('Aucun diet break à proposer aujourd’hui.');
    }
    final active = (await profiles.activeGoal(userId, day))!;
    await profiles.updateGoal(
      active.value.copyWith(
        dietBreakStartDate: SetField<DateTime?>(proposal.startDate),
      ),
      expectedVersion: active.version,
    );
    return recalculate(userId, today: day);
  }

  static DateTime mondayOf(DateTime date) {
    final day = civilDay(date);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  Future<TargetRecalculation> _run(
    String userId,
    DateTime today,
    List<DateTime> mondays,
  ) async {
    final day = civilDay(today);
    final (skip, inputs) = await _load(userId, day);
    if (skip != null) return TargetRecalculation.skipped(skip);
    final (:profile, :goal, :weightKg) = inputs!;
    final transition = await _activeTransition(goal, day);
    final (measured, correction) = await _correction(userId, day, inputs);

    final results = <WeekTargets>[];
    for (final monday in mondays) {
      final (:plan, :days) = await _week(userId, monday);
      final inWeek =
          !day.isBefore(monday) &&
          day.isBefore(monday.add(const Duration(days: 7)));
      // La transition s'applique en écart à la cible de chaque semaine.
      final planning = planner.planWeek(
        weekStart: monday,
        profile: profile,
        goal: goal,
        currentWeightKg: weightKg,
        plannedDays: days ?? const [],
        transition: transition,
        referenceDate: inWeek ? day : null,
        maintenanceCorrectionKcal: correction,
      );
      final snapshots = planning
          .toSnapshots(
            userId: userId,
            computedAt: clock(),
            goalId: goal.id,
            weekPlanId: plan?.id,
            weightKg: weightKg,
          )
          .where((s) => !s.date.isBefore(day))
          .toList();
      results.add(
        WeekTargets(
          weekStart: monday,
          planning: planning,
          report: await targets.saveSnapshots(snapshots, today: day),
        ),
      );
    }
    return TargetRecalculation(
      weightKg: weightKg,
      weeks: results,
      transition: transition,
      measured: measured,
      maintenanceCorrectionKcal: correction,
    );
  }

  /// Dépense mesurée sur les 28 derniers jours et écart avec le maintien
  /// prévu sur la même période.
  Future<(MeasuredExpenditure?, double)> _correction(
    String userId,
    DateTime day,
    _Inputs inputs,
  ) async => (await _window(userId, day)).correction(
    planner.calculator,
    profile: inputs.profile,
    goal: inputs.goal,
    weightKg: inputs.weightKg,
    usualDays: (await _week(userId, mondayOf(day))).days ?? const [],
  );

  Future<_Window> _window(String userId, DateTime day) async {
    final from = _Window.start(day);
    final planned =
        <({DateTime monday, int days, List<PlannedActiveDay>? planned})>[];
    for (
      var monday = mondayOf(from);
      monday.isBefore(day);
      monday = monday.add(const Duration(days: 7))
    ) {
      var inWindow = 0;
      for (var i = 0; i < 7; i++) {
        final d = monday.add(Duration(days: i));
        if (!d.isBefore(from) && d.isBefore(day)) inWindow++;
      }
      if (inWindow == 0) continue;
      planned.add((
        monday: monday,
        days: inWindow,
        planned: (await _week(userId, monday)).days,
      ));
    }
    return _Window(
      today: day,
      weeks: planned,
      meals: await meals.mealsBetween(
        userId,
        from,
        day.subtract(const Duration(days: 1)),
      ),
      weights: await measurements.weights(userId),
    );
  }

  /// Semaine du lundi [monday] : son planning, sinon les séances de la
  /// dernière semaine planifiée avant elle (décision du 2 janvier 2027 : la
  /// semaine habituelle se répète). Une semaine enregistrée sans séance est
  /// une semaine sans sport. Jours null : aucun planning jusque-là.
  Future<({WeekPlan? plan, List<PlannedActiveDay>? days})> _week(
    String userId,
    DateTime monday,
  ) async {
    final plan = await weeks.weekOf(userId, monday);
    if (plan != null) return (plan: plan, days: plan.days);
    final last = await weeks.lastWeekBefore(userId, monday);
    return (
      plan: null,
      days: last == null ? null : repeatedWeekDays(last, monday),
    );
  }

  /// Poids du calcul : tendance des pesées, sinon la dernière.
  double _trendWeight(
    String userId,
    List<WeightHistory> history,
    DateTime day,
  ) =>
      weightProgress
          .analyze(
            userId: userId,
            measurements: history,
            referenceWeightKg: history.last.weight,
            asOf: day,
          )
          .currentTrendWeightKg ??
      history.last.weight;

  /// Profil, objectif actif et poids (tendance, sinon dernière pesée).
  Future<(TargetRecalculationSkip?, _Inputs?)> _load(
    String userId,
    DateTime day,
  ) async {
    final consent = await consents.consent(
      userId,
      ConsentKind.medicalDisclaimer,
    );
    if (consent == null || !consent.covers(medicalDisclaimerVersion)) {
      return (TargetRecalculationSkip.disclaimerNotAccepted, null);
    }
    final profile = await profiles.profile(userId);
    if (profile == null) return (TargetRecalculationSkip.noProfile, null);
    final b = profile.birthDate;
    var age = day.year - b.year;
    if (day.month < b.month || (day.month == b.month && day.day < b.day)) {
      age--;
    }
    if (age < planner.calculator.config.minimumAdultAge) {
      return (TargetRecalculationSkip.underage, null);
    }
    final goal = (await profiles.activeGoal(userId, day))?.value;
    if (goal == null) return (TargetRecalculationSkip.noGoal, null);
    final history = await measurements.weights(userId);
    if (history.isEmpty) return (TargetRecalculationSkip.noWeight, null);
    final weightKg = _trendWeight(userId, history, day);
    return (null, (profile: profile, goal: goal, weightKg: weightKg));
  }

  /// Transition de l'objectif en attente ou en cours au jour [day].
  Future<NutritionTransition?> _activeTransition(
    UserGoal goal,
    DateTime day,
  ) async {
    for (final t in await transitions.forGoal(goal.id)) {
      final status = transitionService
          .calculateProgress(transition: t, date: day)
          .status;
      if (status == NutritionTransitionStatus.pending ||
          status == NutritionTransitionStatus.inProgress) {
        return t;
      }
    }
    return null;
  }
}
