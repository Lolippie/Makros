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
  /// sportif (sans séance : jours de repos). [today] : jour local.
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
    final plan = await weeks.weekOf(userId, day);
    final (_, correction) = await _correction(userId, day, inputs);
    final calculation = planner.calculator.calculate(
      profile: profile,
      goal: goal,
      currentWeightKg: weightKg,
      plannedDays: plan?.days ?? const [],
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
      final plan = await weeks.weekOf(userId, monday);
      final inWeek =
          !day.isBefore(monday) &&
          day.isBefore(monday.add(const Duration(days: 7)));
      // La transition s'applique en écart à la cible de chaque semaine.
      final planning = planner.planWeek(
        weekStart: monday,
        profile: profile,
        goal: goal,
        currentWeightKg: weightKg,
        plannedDays: plan?.days ?? const [],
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
  /// estimé sur la même période (séances prévues de chaque semaine). Sans
  /// données suffisantes : (null, 0).
  Future<(MeasuredExpenditure?, double)> _correction(
    String userId,
    DateTime day,
    _Inputs inputs,
  ) async {
    final (:profile, :goal, :weightKg) = inputs;
    final from = day.subtract(const Duration(days: expenditureWindowDays));
    // Diet break dans la période : la pente des pesées reflète surtout de
    // l'eau, le maintien reste estimé.
    if (dietBreakDistortsWeights(goal, from, day)) return (null, 0.0);
    // Maintien estimé, pondéré par les jours de chaque semaine de la
    // fenêtre.
    var estimated = 0.0;
    var counted = 0;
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
      final plan = await weeks.weekOf(userId, monday);
      final maintenance = planner.calculator
          .calculate(
            profile: profile,
            goal: goal,
            currentWeightKg: weightKg,
            plannedDays: plan?.days ?? const [],
            referenceDate: day,
          )
          .maintenanceCaloriesKcal;
      estimated += maintenance * inWindow;
      counted += inWindow;
    }
    if (counted == 0) return (null, 0.0);
    estimated /= counted;
    final measured = measureExpenditure(
      meals: await meals.mealsBetween(
        userId,
        from,
        day.subtract(const Duration(days: 1)),
      ),
      weights: await measurements.weights(userId),
      today: day,
      minimumDayCalories: estimated * completeDayShare,
    );
    if (measured == null) return (null, 0.0);
    return (measured, measured.kcalPerDay - estimated);
  }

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
    final weightKg =
        weightProgress
            .analyze(
              userId: userId,
              measurements: history,
              referenceWeightKg: history.last.weight,
              asOf: day,
            )
            .currentTrendWeightKg ??
        history.last.weight;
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
