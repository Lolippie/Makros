import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

/// Raison pour laquelle aucune cible n'a été recalculée.
enum TargetRecalculationSkip { noProfile, noGoal, noWeight }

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
      transition = null;

  const TargetRecalculation({
    required double this.weightKg,
    required this.weeks,
    this.transition,
  }) : skipped = null;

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
    final plan = await weeks.weekOf(userId, day);
    final target = planner.calculator
        .calculate(
          profile: profile,
          goal: goal,
          currentWeightKg: weightKg,
          plannedDays: plan?.days ?? const [],
          referenceDate: day,
        )
        .targetCaloriesKcal;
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
    );
  }

  /// Profil, objectif actif et poids (tendance, sinon dernière pesée).
  Future<(TargetRecalculationSkip?, _Inputs?)> _load(
    String userId,
    DateTime day,
  ) async {
    final profile = await profiles.profile(userId);
    if (profile == null) return (TargetRecalculationSkip.noProfile, null);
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
