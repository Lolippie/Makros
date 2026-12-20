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
      transitionOutdated = false;

  const TargetRecalculation({
    required double this.weightKg,
    required this.weeks,
    this.transitionOutdated = false,
  }) : skipped = null;

  final TargetRecalculationSkip? skipped;

  /// Poids utilisé : tendance des pesées, sinon dernière pesée.
  final double? weightKg;
  final List<WeekTargets> weeks;

  /// La transition en cours visait une autre cible : les calories ont été
  /// calculées sans elle ; une nouvelle transition est à proposer.
  final bool transitionOutdated;

  bool get done => skipped == null;
}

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
    final profile = await profiles.profile(userId);
    if (profile == null) {
      return const TargetRecalculation.skipped(
        TargetRecalculationSkip.noProfile,
      );
    }
    final goal = (await profiles.activeGoal(userId, day))?.value;
    if (goal == null) {
      return const TargetRecalculation.skipped(TargetRecalculationSkip.noGoal);
    }
    final history = await measurements.weights(userId);
    if (history.isEmpty) {
      return const TargetRecalculation.skipped(
        TargetRecalculationSkip.noWeight,
      );
    }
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
    final transition = await _activeTransition(goal, day);

    var outdated = false;
    final results = <WeekTargets>[];
    for (final monday in mondays) {
      final plan = await weeks.weekOf(userId, monday);
      final inWeek =
          !day.isBefore(monday) &&
          day.isBefore(monday.add(const Duration(days: 7)));
      NutritionPlanningResult planWith(NutritionTransition? t) =>
          planner.planWeek(
            weekStart: monday,
            profile: profile,
            goal: goal,
            currentWeightKg: weightKg,
            plannedDays: plan?.days ?? const [],
            transition: t,
            referenceDate: inWeek ? day : null,
          );
      NutritionPlanningResult planning;
      if (transition != null && !outdated) {
        try {
          planning = planWith(transition);
        } on StateError {
          // Cible de transition différente de la cible recalculée.
          outdated = true;
          planning = planWith(null);
        }
      } else {
        planning = planWith(null);
      }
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
      transitionOutdated: outdated,
    );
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
