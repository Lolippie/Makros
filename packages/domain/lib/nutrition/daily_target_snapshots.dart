import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'results/macro_calculation_result.dart';
import 'results/nutrition_planning_result.dart';

TargetFeasibility feasibilityOf(MacroCalculationStatus status) =>
    switch (status) {
      MacroCalculationStatus.valid => TargetFeasibility.valid,
      MacroCalculationStatus.warning => TargetFeasibility.warning,
      MacroCalculationStatus.invalid => TargetFeasibility.invalid,
    };

MacroCalculationStatus macroStatusOf(TargetFeasibility feasibility) =>
    switch (feasibility) {
      TargetFeasibility.valid => MacroCalculationStatus.valid,
      TargetFeasibility.warning => MacroCalculationStatus.warning,
      TargetFeasibility.invalid => MacroCalculationStatus.invalid,
    };

extension NutritionPlanningSnapshots on NutritionPlanningResult {
  /// Instantanés des 7 cibles de la semaine, à enregistrer selon
  /// [DailyTargetFreezePolicy] (jours commencés figés). [weightKg] : poids
  /// utilisé pour le calcul.
  List<DailyTargetSnapshot> toSnapshots({
    required String userId,
    required DateTime computedAt,
    String? goalId,
    String? weekPlanId,
    double? weightKg,
  }) {
    final version =
        '${distribution.appliedRecommendation.referenceVersion}'
        '/${distribution.mode.name}';
    return [
      for (final day in days)
        DailyTargetSnapshot(
          userId: userId,
          date: day.date,
          target: day.targetMacros,
          feasibility: feasibilityOf(day.macroStatus),
          caloriesKcal: day.caloriesKcal,
          referenceCaloriesKcal: day.referenceCaloriesKcal,
          exerciseCaloriesKcal: day.exerciseCaloriesKcal,
          calculationVersion: version,
          computedAt: computedAt,
          goalId: goalId,
          weekPlanId: weekPlanId,
          weightKg: weightKg,
        ),
    ];
  }
}

/// Entrées de `DailyNutritionService.calculate` à partir d'une cible figée.
/// [plannedDay] : journée saisie (séances, notes), ou null.
PlannedDailyInput dailyInputFromSnapshot(
  DailyTargetSnapshot snapshot, {
  PlannedActiveDay? plannedDay,
}) {
  if (plannedDay != null && civilDay(plannedDay.date) != snapshot.date) {
    throw ArgumentError('La journée planifiée ne correspond pas à la cible.');
  }
  return (
    plannedDay: PlannedActiveDay(
      id: plannedDay?.id ?? 'snapshot-${snapshot.date.toIso8601String()}',
      weekPlanId: plannedDay?.weekPlanId ?? snapshot.weekPlanId ?? '',
      date: snapshot.date,
      sessions: plannedDay?.sessions ?? const [],
      notes: plannedDay?.notes,
      targetMacros: snapshot.target,
    ),
    macroStatus: macroStatusOf(snapshot.feasibility),
  );
}
