import 'package:makros_models/models.dart';

import 'config/nutrition_target_distribution_config.dart';
import 'nutrition_calculator_service.dart';
import 'nutrition_target_distribution_service.dart';
import 'nutrition_transition_service.dart';
import 'results/nutrition_planning_result.dart';

/// Orchestre le calcul énergétique, la transition éventuelle et la répartition.
///
/// Le même planning sportif sert au calcul de la moyenne hebdomadaire et
/// à la redistribution journalière : aucune séance n'est comptée deux fois.
class NutritionPlanningService {
  const NutritionPlanningService({
    this.calculator = const NutritionCalculatorService(),
    this.transitionService = const NutritionTransitionService(),
    this.distributionService = const NutritionTargetDistributionService(),
  });

  final NutritionCalculatorService calculator;
  final NutritionTransitionService transitionService;
  final NutritionTargetDistributionService distributionService;

  NutritionPlanningResult planWeek({
    required DateTime weekStart,
    required UserProfile profile,
    required UserGoal goal,
    required double currentWeightKg,
    required List<PlannedActiveDay> plannedDays,
    MacroDistributionPreferences preferences =
        const MacroDistributionPreferences(),
    NutritionTransition? transition,
    DateTime? referenceDate,
  }) {
    final start = DateTime.utc(weekStart.year, weekStart.month, weekStart.day);
    if (start.weekday != DateTime.monday) {
      throw ArgumentError.value(
        weekStart,
        'weekStart',
        'Le début de semaine doit être un lundi civil.',
      );
    }
    // Audit 1 : valider les dates du planning avant les calculs énergétiques.
    final seenDays = <DateTime>{};
    for (final day in plannedDays) {
      final civilDate = DateTime.utc(
        day.date.year,
        day.date.month,
        day.date.day,
      );
      if (civilDate.isBefore(start) ||
          !civilDate.isBefore(start.add(const Duration(days: 7)))) {
        throw ArgumentError('Activité hors de la semaine demandée.');
      }
      if (!seenDays.add(civilDate)) {
        throw ArgumentError('Deux entrées pour le même jour civil.');
      }
    }
    if (transition != null && transition.userGoalId != goal.id) {
      throw ArgumentError(
        'La transition doit appartenir à l’objectif utilisateur fourni.',
      );
    }

    // Audit 2 : la date de référence doit représenter une journée de la
    // semaine calculée, pour éviter une estimation historique incohérente.
    if (referenceDate != null) {
      final civilReference = DateTime.utc(
        referenceDate.year,
        referenceDate.month,
        referenceDate.day,
      );
      if (civilReference.isBefore(start) ||
          !civilReference.isBefore(start.add(const Duration(days: 7)))) {
        throw ArgumentError(
          'referenceDate doit appartenir à la semaine demandée.',
        );
      }
    }

    // Une date explicite évite un résultat dépendant de l'horloge système.
    // Par défaut, les besoins sont évalués au début de la semaine demandée.
    final calculation = calculator.calculate(
      profile: profile,
      goal: goal,
      currentWeightKg: currentWeightKg,
      plannedDays: plannedDays,
      referenceDate: referenceDate ?? start,
    );

    // Une transition créée à partir d'une ancienne cible ne doit pas être
    // réutilisée silencieusement après un recalcul des besoins énergétiques.
    if (transition != null &&
        (!transition.targetCalories.isFinite ||
            (transition.targetCalories - calculation.targetCaloriesKcal).abs() >
                0.01)) {
      throw StateError(
        'La cible de la transition ne correspond pas à la cible recalculée. '
        'Recréer ou actualiser la transition avant de planifier.',
      );
    }

    // Audit 4 : une seule estimation par séance est partagée avec le
    // distributeur. Le calculateur utilise la même formule et le même poids.
    final sessionCaloriesByDate = <DateTime, double>{};
    for (final day in plannedDays) {
      if (!day.hasActivity) continue;
      final sportType = day.sportType;
      final intensity = day.intensity;
      final duration = day.plannedDurationMinutes;
      if (sportType == null || intensity == null || duration == null) {
        throw ArgumentError(
          'Une journée active nécessite sport, intensité et durée.',
        );
      }
      final date = DateTime.utc(day.date.year, day.date.month, day.date.day);
      sessionCaloriesByDate[date] = calculator.calculateSessionCalories(
        weightKg: currentWeightKg,
        durationMinutes: duration,
        metValue: calculator.getMetValue(
          sportType: sportType,
          intensity: intensity,
        ),
      );
    }
    final summedSessionCalories = sessionCaloriesByDate.values.fold<double>(
      0.0,
      (total, value) => total + value,
    );
    final expectedSessionCalories = calculation.weeklyExerciseCaloriesKcal;
    final tolerance =
        1e-9 *
        (expectedSessionCalories.abs() > 1.0
            ? expectedSessionCalories.abs()
            : 1.0);
    if (!summedSessionCalories.isFinite ||
        (summedSessionCalories - expectedSessionCalories).abs() > tolerance) {
      throw StateError('Incohérence entre les dépenses sportives calculées.');
    }

    final distribution = distributionService.distribute(
      weekStart: start,
      weightKg: currentWeightKg,
      goal: _distributionGoal(goal.type),
      preferences: preferences,
      plannedDays: plannedDays,
      caloriesForDate: (date) => transition == null
          ? calculation.targetCaloriesKcal
          : transitionService.calculateCaloriesAtDate(
              transition: transition,
              date: date,
            ),
      exerciseCaloriesForDay: (day) =>
          sessionCaloriesByDate[DateTime.utc(
            day.date.year,
            day.date.month,
            day.date.day,
          )] ??
          0.0,
    );

    // Règle A2 : les journées insuffisantes restent visibles, donc le
    // distributeur retourne toujours sept journées.
    if (distribution.days.length != 7) {
      throw StateError('Un planning doit contenir sept journées.');
    }
    if (!distribution.weeklyEnergyBudgetKcal.isFinite ||
        distribution.weeklyEnergyBudgetKcal <= 0) {
      throw StateError('Budget énergétique hebdomadaire invalide.');
    }

    return NutritionPlanningResult(
      calculation: calculation,
      distribution: distribution,
      usesTransition: transition != null,
    );
  }

  NutritionGoalType _distributionGoal(GoalType goal) => switch (goal) {
    GoalType.cut => NutritionGoalType.cut,
    GoalType.maintenance => NutritionGoalType.maintenance,
    GoalType.bulk => NutritionGoalType.bulk,
  };
}
