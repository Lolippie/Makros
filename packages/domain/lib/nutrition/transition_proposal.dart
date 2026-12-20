import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Proposition de transition calorique (GOAL-05, décisions du
/// 20 décembre 2026).

/// Palier : 100 kcal toutes les semaines.
const transitionStepCalories = 100.0;
const transitionStepDays = 7;

/// Écart minimal entre départ et cible pour proposer une transition ; en
/// dessous, la nouvelle cible s'applique directement.
const transitionThresholdKcal = 200.0;

/// Apport réel : moyenne des 7 derniers jours saisis (au moins 4), sur les
/// 28 derniers jours, aujourd'hui exclu (journée en cours).
const intakeDays = 7;
const minimumIntakeDays = 4;
const intakeLookbackDays = 28;

enum TransitionStartSource { intake, previousTarget }

class TransitionStartingPoint {
  const TransitionStartingPoint(this.calories, this.source, {this.days = 0});

  final double calories;
  final TransitionStartSource source;

  /// Jours saisis pris en compte (apport réel).
  final int days;
}

/// Point de départ : apport réel moyen si assez de jours sont saisis,
/// sinon [previousTargetCalories] ; null si aucun des deux n'existe.
TransitionStartingPoint? transitionStartingPoint({
  required List<Meal> meals,
  required DateTime today,
  double? previousTargetCalories,
}) {
  final day = civilDay(today);
  final from = day.subtract(const Duration(days: intakeLookbackDays));
  final byDay = <DateTime, double>{};
  for (final meal in meals) {
    final d = civilDay(meal.date);
    if (d.isBefore(from) || !d.isBefore(day)) continue;
    byDay[d] = (byDay[d] ?? 0) + meal.totalMacros.calories;
  }
  final logged =
      (byDay.entries.where((e) => e.value > 0).toList()
            ..sort((a, b) => b.key.compareTo(a.key)))
          .take(intakeDays)
          .toList();
  if (logged.length >= minimumIntakeDays) {
    final total = logged.fold<double>(0, (sum, e) => sum + e.value);
    return TransitionStartingPoint(
      total / logged.length,
      TransitionStartSource.intake,
      days: logged.length,
    );
  }
  if (previousTargetCalories != null && previousTargetCalories > 0) {
    return TransitionStartingPoint(
      previousTargetCalories,
      TransitionStartSource.previousTarget,
    );
  }
  return null;
}

/// Transition de [startingCalories] vers [targetCalories] à partir de
/// [startDate], ou null si l'écart est sous [transitionThresholdKcal].
NutritionTransition? transitionBetween({
  required String id,
  required String goalId,
  required double startingCalories,
  required double targetCalories,
  required DateTime startDate,
}) {
  if ((targetCalories - startingCalories).abs() < transitionThresholdKcal) {
    return null;
  }
  return NutritionTransition(
    id: id,
    userGoalId: goalId,
    startingCalories: startingCalories,
    targetCalories: targetCalories,
    stepCalories: transitionStepCalories,
    stepDurationDays: transitionStepDays,
    startDate: civilDay(startDate),
  );
}
