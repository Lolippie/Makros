import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import '../nutrition/results/daily_nutrition_result.dart';
import '../progress/body_trend.dart';
import '../nutrition/config/secondary_nutrition_config.dart';

/// Verdict d'un jour passé (décisions du 20 décembre 2026).
enum DashboardDayOutcome {
  /// Calories et protéines atteintes.
  succeeded,

  /// Au moins l'une des deux manquée ou dépassée.
  missed,

  /// Aucun repas saisi : on ne sait pas, ni réussi ni manqué.
  notLogged,

  /// Validé à la main sans repas : traité, jamais réussi.
  treatedWithoutMeals,

  /// Pas de cible ce jour-là (aucune cible figée, ou jour invalide A2).
  noTarget,
}

DashboardDayOutcome dashboardOutcome(DailyNutritionResult day) {
  if (day.mealCount == 0) {
    return day.isManuallyValidated
        ? DashboardDayOutcome.treatedWithoutMeals
        : DashboardDayOutcome.notLogged;
  }
  final a = day.achievement;
  if (day.target == null || a == null) return DashboardDayOutcome.noTarget;
  return a.calories == true && a.protein == true
      ? DashboardDayOutcome.succeeded
      : DashboardDayOutcome.missed;
}

class NutritionDashboard {
  const NutritionDashboard({
    required this.days,
    required this.averageConsumed,
    required this.averageTarget,
    required this.currentStreak,
    required this.bestStreak,
  });

  /// Jours de la période, du plus ancien au plus récent.
  final List<(DateTime, DashboardDayOutcome)> days;

  /// Moyennes sur les jours avec repas et cible ; null s'il n'y en a pas.
  final Macros? averageConsumed;
  final Macros? averageTarget;

  /// Jours réussis consécutifs jusqu'au dernier jour de la période.
  final int currentStreak;
  final int bestStreak;

  /// Repère de fibres (adultes, ANSES), celui de [SecondaryNutritionConfig].
  static final fiberGoalGrams = const SecondaryNutritionConfig().fiberGrams;

  /// Fibres consommées en moyenne ; null si une valeur manque (étiquette
  /// sans fibres) : jamais remplacée par 0.
  double? get averageFiberGrams => averageConsumed?.fiber;

  /// Vrai ou faux face au repère de 30 g ; null si inconnu.
  bool? get fiberGoalReached {
    final fiber = averageFiberGrams;
    return fiber == null ? null : fiber >= fiberGoalGrams;
  }

  int count(DashboardDayOutcome outcome) =>
      days.where((d) => d.$2 == outcome).length;

  /// Réussis / (réussis + manqués) ; null sans jour évaluable. Les jours
  /// non saisis, traités sans repas ou sans cible n'y entrent pas.
  double? get successRate {
    final ok = count(DashboardDayOutcome.succeeded);
    final evaluated = ok + count(DashboardDayOutcome.missed);
    return evaluated == 0 ? null : ok / evaluated;
  }
}

/// Synthèse nutritionnelle de bilans journaliers déjà calculés
/// (`DailyNutritionService`), un par jour passé de la période.
NutritionDashboard nutritionDashboard(List<DailyNutritionResult> results) {
  final sorted = [...results]..sort((a, b) => a.date.compareTo(b.date));
  final days = [
    for (final r in sorted) (civilDay(r.date), dashboardOutcome(r)),
  ];

  var consumed = Macros.zero;
  var target = Macros.zero;
  var counted = 0;
  for (final r in sorted) {
    if (r.mealCount == 0 || r.target == null) continue;
    consumed = consumed + r.consumed;
    target = target + r.target!;
    counted++;
  }

  var streak = 0;
  var best = 0;
  for (final (_, outcome) in days) {
    streak = outcome == DashboardDayOutcome.succeeded ? streak + 1 : 0;
    if (streak > best) best = streak;
  }

  return NutritionDashboard(
    days: days,
    averageConsumed: counted == 0 ? null : consumed * (1 / counted),
    averageTarget: counted == 0 ? null : target * (1 / counted),
    currentStreak: streak,
    bestStreak: best,
  );
}

/// Corps : tendances sur la période (null sans mesure). Masse musculaire
/// dans l'unité de la dernière mesure, jamais convertie.
class BodyDashboard {
  const BodyDashboard({
    required this.weightKg,
    required this.bodyFatPercent,
    required this.muscleMass,
    required this.muscleMassUnit,
    required this.waistCm,
  });

  final BodyTrend? weightKg;
  final BodyTrend? bodyFatPercent;
  final BodyTrend? muscleMass;
  final MuscleMassUnit? muscleMassUnit;
  final BodyTrend? waistCm;
}

/// [period] : durée de la période, qui sert de fenêtre aux écarts.
BodyDashboard bodyDashboard({
  required List<WeightHistory> weights,
  required List<BodyFatHistory> bodyFat,
  required List<MuscleMassHistory> muscleMass,
  required List<BodyMeasurement> measurements,
  required Duration period,
}) {
  MuscleMassHistory? lastMuscle;
  for (final m in muscleMass) {
    if (lastMuscle == null || m.measuredAt.isAfter(lastMuscle.measuredAt)) {
      lastMuscle = m;
    }
  }
  final unit = lastMuscle?.unit;
  return BodyDashboard(
    weightKg: bodyTrend([
      for (final w in weights) (w.measuredAt, w.weight),
    ], window: period),
    bodyFatPercent: bodyTrend([
      for (final b in bodyFat) (b.measuredAt, b.bodyFatPercentage),
    ], window: period),
    muscleMass: unit == null
        ? null
        : muscleMassTrend(muscleMass, unit, window: period),
    muscleMassUnit: unit,
    waistCm: measurementTrend(
      measurements,
      BodyMeasurementType.waist,
      window: period,
    ),
  );
}
