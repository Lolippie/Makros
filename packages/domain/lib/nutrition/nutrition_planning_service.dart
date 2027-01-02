import 'dart:math';

import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'config/nutrition_target_distribution_config.dart';
import 'nutrition_calculator_service.dart';
import 'nutrition_target_distribution_service.dart';
import 'nutrition_transition_service.dart';
import 'results/nutrition_planning_result.dart';

/// Poids de référence des protéines et lipides (g/kg) : le poids réel,
/// sauf obésité (IMC > 30) où l'on prend un poids ajusté, poids à IMC 25
/// + 40 % de l'excédent (décision du 20 décembre 2026). Sans quoi 2 g/kg
/// à 120 kg donneraient 240 g de protéines par jour.
double macroReferenceWeightKg({
  required double weightKg,
  required double heightCm,
}) {
  final h = heightCm / 100;
  if (h <= 0 || weightKg / (h * h) <= 30) return weightKg;
  final ideal = 25 * h * h;
  return ideal + 0.4 * (weightKg - ideal);
}

/// Protéines et lipides choisis pour [goal], sinon les valeurs conseillées.
MacroDistributionPreferences macroPreferencesOf(UserGoal goal) {
  final protein = goal.proteinGramsPerKg;
  final fat = goal.fatGramsPerKg;
  return protein == null || fat == null
      ? const MacroDistributionPreferences()
      : MacroDistributionPreferences(
          mode: NutritionRecommendationMode.custom,
          proteinGramsPerKg: protein,
          fatGramsPerKg: fat,
        );
}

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

  /// Planifie une [WeekPlan] persistée : valide sa cohérence et son
  /// appartenance à l'utilisateur, puis délègue à [planWeek].
  NutritionPlanningResult planWeekPlan({
    required WeekPlan weekPlan,
    required UserProfile profile,
    required UserGoal goal,
    required double currentWeightKg,
    MacroDistributionPreferences? preferences,
    NutritionTransition? transition,
    DateTime? referenceDate,
  }) {
    weekPlan.validate();
    if (weekPlan.userId != profile.userId) {
      throw ArgumentError('La semaine doit appartenir au profil fourni.');
    }
    return planWeek(
      weekStart: weekPlan.weekStart,
      profile: profile,
      goal: goal,
      currentWeightKg: currentWeightKg,
      plannedDays: weekPlan.days,
      preferences: preferences,
      transition: transition,
      referenceDate: referenceDate,
    );
  }

  NutritionPlanningResult planWeek({
    required DateTime weekStart,
    required UserProfile profile,
    required UserGoal goal,
    required double currentWeightKg,
    required List<PlannedActiveDay> plannedDays,
    MacroDistributionPreferences? preferences,
    NutritionTransition? transition,
    DateTime? referenceDate,
    double maintenanceCorrectionKcal = 0,
  }) {
    final start = civilDay(weekStart);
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
      final civilDate = civilDay(day.date);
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
      final civilReference = civilDay(referenceDate);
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
      maintenanceCorrectionKcal: maintenanceCorrectionKcal,
    );

    // Transition appliquée en écart (décision du 20 décembre 2026) : l'écart
    // restant à une date, (calories de transition − cible de transition),
    // s'ajoute à la cible de la semaine. La cible varie avec les séances
    // prévues : une transition ne devient pas caduque à chaque planning.
    // Jamais sous le plancher de santé.
    // Diet break d'une sèche : maintien (corrigé par la dépense mesurée),
    // prioritaire sur la transition. Les macros gardent la répartition de
    // la sèche : protéines identiques, le surplus va surtout aux glucides.
    double caloriesAt(DateTime date) => goal.isDietBreakDay(date)
        ? max(
            calculation.minimumCaloriesKcal,
            calculation.maintenanceCaloriesKcal,
          )
        : transition == null
        ? calculation.targetCaloriesKcal
        : max(
            calculation.minimumCaloriesKcal,
            calculation.targetCaloriesKcal +
                transitionService.calculateCaloriesAtDate(
                  transition: transition,
                  date: date,
                ) -
                transition.targetCalories,
          );

    // Audit 4 : une seule estimation par séance est partagée avec le
    // distributeur. Le calculateur utilise la même formule et le même poids.
    final sessionCaloriesByDate = <DateTime, double>{};
    for (final day in plannedDays) {
      if (!day.hasActivity) continue;
      // Somme de toutes les séances du jour (plusieurs séances possibles).
      sessionCaloriesByDate[civilDay(day.date)] = calculator
          .calculateDayExerciseCalories(weightKg: currentWeightKg, day: day);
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
      weightKg: macroReferenceWeightKg(
        weightKg: currentWeightKg,
        heightCm: profile.height,
      ),
      goal: _distributionGoal(goal.type),
      preferences: preferences ?? macroPreferencesOf(goal),
      minimumCaloriesKcal: calculation.minimumCaloriesKcal,
      variesWithSport: profile.variesWithSport,
      plannedDays: plannedDays,
      caloriesForDate: caloriesAt,
      exerciseCaloriesForDay: (day) =>
          sessionCaloriesByDate[civilDay(day.date)] ?? 0.0,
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
      usesDietBreak: [
        for (var i = 0; i < 7; i++) start.add(Duration(days: i)),
      ].any(goal.isDietBreakDay),
    );
  }

  NutritionGoalType _distributionGoal(GoalType goal) => switch (goal) {
    GoalType.cut => NutritionGoalType.cut,
    GoalType.maintenance => NutritionGoalType.maintenance,
    GoalType.bulk => NutritionGoalType.bulk,
  };
}
