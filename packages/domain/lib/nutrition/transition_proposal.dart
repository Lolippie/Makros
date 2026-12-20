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

/// Journée retenue pour l'apport réel : au moins la moitié de la cible
/// (une journée à moitié saisie fausserait la moyenne vers le bas).
const completeDayShare = 0.5;

enum TransitionStartSource { intake, previousTarget }

class TransitionStartingPoint {
  const TransitionStartingPoint(
    this.calories,
    this.source, {
    this.days = 0,
    this.raisedToMinimum = false,
  });

  final double calories;
  final TransitionStartSource source;

  /// Jours saisis pris en compte (apport réel).
  final int days;

  /// Départ relevé au plancher de santé.
  final bool raisedToMinimum;
}

/// Point de départ : apport réel moyen si assez de jours complets sont
/// saisis (au moins [completeDayShare] × [targetCalories]), sinon
/// [previousTargetCalories] ; null si aucun des deux n'existe. Jamais sous
/// [minimumCalories] (plancher de santé).
TransitionStartingPoint? transitionStartingPoint({
  required List<Meal> meals,
  required DateTime today,
  double? previousTargetCalories,
  double? targetCalories,
  double minimumCalories = 0,
}) {
  final day = civilDay(today);
  final from = day.subtract(const Duration(days: intakeLookbackDays));
  final byDay = <DateTime, double>{};
  for (final meal in meals) {
    final d = civilDay(meal.date);
    if (d.isBefore(from) || !d.isBefore(day)) continue;
    byDay[d] = (byDay[d] ?? 0) + meal.totalMacros.calories;
  }
  final completeFrom = targetCalories == null
      ? 0.0
      : targetCalories * completeDayShare;
  final logged =
      (byDay.entries
              .where((e) => e.value > 0 && e.value >= completeFrom)
              .toList()
            ..sort((a, b) => b.key.compareTo(a.key)))
          .take(intakeDays)
          .toList();
  TransitionStartingPoint floored(
    double calories,
    TransitionStartSource source, {
    int days = 0,
  }) => TransitionStartingPoint(
    calories < minimumCalories ? minimumCalories : calories,
    source,
    days: days,
    raisedToMinimum: calories < minimumCalories,
  );
  if (logged.length >= minimumIntakeDays) {
    final total = logged.fold<double>(0, (sum, e) => sum + e.value);
    return floored(
      total / logged.length,
      TransitionStartSource.intake,
      days: logged.length,
    );
  }
  if (previousTargetCalories != null && previousTargetCalories > 0) {
    return floored(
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
