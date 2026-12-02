import 'dart:math' as math;
import 'package:makros_models/models.dart';
import 'config/nutrition_activity_redistribution_config.dart';
import 'exceptions/nutrition_activity_redistribution_exception.dart';
import 'macro_calculator_service.dart';
import 'results/nutrition_activity_redistribution_result.dart';
import 'results/macro_calculation_result.dart';

/// Redistribue un budget hebdomadaire existant sans recalculer les besoins.
/// Ne doit pas être appliqué après un autre mécanisme de redistribution sportive.
class NutritionActivityRedistributionService {
  const NutritionActivityRedistributionService({
    this.config = const NutritionActivityRedistributionConfig(),
    this.macroCalculator = const MacroCalculatorService(),
  });

  final NutritionActivityRedistributionConfig config;
  final MacroCalculatorService macroCalculator;

  /// Les dates de planning sont des dates civiles (année/mois/jour),
  /// indépendamment de l'heure et du fuseau de l'objet DateTime.
  DateTime _civil(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  double calculateActivityScore({required PlannedActiveDay day}) {
    config.validate();
    if (!day.hasActivity) return 0;
    final minutes = day.plannedDurationMinutes;
    if (minutes == null || minutes <= 0) {
      throw const NutritionActivityRedistributionException(
        NutritionActivityRedistributionErrorCode.invalidActivityDuration,
        'Durée sportive absente ou non positive.',
      );
    }
    if (day.sportType == null) {
      throw ArgumentError('Type de sport manquant pour une journée active.');
    }
    final coefficient = switch (day.sportType!) {
      SportType.running => 1.3,
      SportType.gym => 1.0,
      _ => 1.0,
    };
    final score = minutes / 60 * coefficient;
    if (!score.isFinite) throw StateError('Score sportif non fini.');
    return math.min(config.maxActivityScore, score);
  }

  NutritionActivityRedistributionResult calculateWeeklyPlan({
    required List<PlannedActiveDay> days,
    required Map<DateTime, double> referenceCaloriesByDate,
    required double weightKg,
    required GoalType goalType,
  }) {
    config.validate();
    if (!weightKg.isFinite || weightKg <= 0)
      throw ArgumentError.value(weightKg, 'weightKg');
    if (days.length != 7) {
      throw const NutritionActivityRedistributionException(
        NutritionActivityRedistributionErrorCode.invalidDayCount,
        'Sept journées sont nécessaires.',
      );
    }
    final sorted = List<PlannedActiveDay>.of(days)
      ..sort((a, b) => _civil(a.date).compareTo(_civil(b.date)));
    final first = _civil(sorted.first.date);
    final seen = <DateTime>{};
    for (var i = 0; i < 7; i++) {
      final date = _civil(sorted[i].date);
      if (!seen.add(date)) {
        throw const NutritionActivityRedistributionException(
          NutritionActivityRedistributionErrorCode.duplicateDay,
          'Jour civil dupliqué.',
        );
      }
      if (date != first.add(Duration(days: i))) {
        throw const NutritionActivityRedistributionException(
          NutritionActivityRedistributionErrorCode.invalidDayCount,
          'La semaine doit être continue.',
        );
      }
    }
    if (first.weekday != DateTime.monday) {
      throw const NutritionActivityRedistributionException(
        NutritionActivityRedistributionErrorCode.invalidWeekStart,
        'La semaine commence un lundi.',
      );
    }
    final refs = <DateTime, double>{};
    for (final entry in referenceCaloriesByDate.entries) {
      if (!entry.value.isFinite || entry.value <= 0) {
        throw ArgumentError.value(
          entry.value,
          'referenceCaloriesByDate',
          'Calories non positives ou non finies.',
        );
      }
      final key = _civil(entry.key);
      if (refs.containsKey(key)) {
        throw ArgumentError('Deux références pour une même date civile.');
      }
      refs[key] = entry.value;
    }
    final reference = <double>[];
    final scores = <double>[];
    for (final day in sorted) {
      final date = _civil(day.date);
      final calories = refs[date];
      if (calories == null) {
        throw const NutritionActivityRedistributionException(
          NutritionActivityRedistributionErrorCode.missingReference,
          'Référence calorique manquante.',
        );
      }
      reference.add(calories);
      scores.add(calculateActivityScore(day: day));
    }
    final minimum = macroCalculator.calculateMinimumCalories(
      weightKg: weightKg,
      goalType: goalType,
    );
    if (!minimum.isFinite || minimum < 0) {
      throw StateError('Minimum calorique calculé invalide.');
    }
    final totalReference = reference.fold<double>(0, (a, b) => a + b);
    if (!totalReference.isFinite) {
      throw ArgumentError.value(
        totalReference,
        'referenceCaloriesByDate',
        'Le budget hebdomadaire dépasse la plage numérique autorisée.',
      );
    }
    final meanScore = scores.reduce((a, b) => a + b) / 7;
    final delta = scores
        .map((score) => (score - meanScore) * config.caloriesPerScorePoint)
        .toList();
    // Centre exactement les deltas : la dernière journée compense
    // les erreurs d'arrondi accumulées sur les six premières.
    delta[6] = -delta.take(6).fold<double>(0, (sum, value) => sum + value);
    if (delta.any((value) => !value.isFinite)) {
      throw StateError('Redistribution calorique non finie.');
    }
    final requestedScale = delta.any((v) => v.abs() > 1e-12) ? 1.0 : 0.0;
    var scale = requestedScale;
    var limit = ActivityRedistributionLimitReason.none;
    DateTime? limitingDate;

    // Une journée déjà infaisable ne doit pas financer une autre journée.
    if (reference.any((value) => value < minimum - 1e-9) &&
        requestedScale > 0) {
      scale = 0;
      limit = ActivityRedistributionLimitReason.minimumCalories;
      limitingDate = _civil(
        sorted[reference.indexWhere((v) => v < minimum - 1e-9)].date,
      );
    } else {
      for (var i = 0; i < 7; i++) {
        final adjustment = delta[i];
        if (adjustment.abs() < 1e-12) continue;
        final absoluteLimit = math.min(
          config.maxDailyVariationCalories,
          reference[i] * config.maxDailyVariationFraction,
        );
        final maxScale = absoluteLimit / adjustment.abs();
        if (!maxScale.isFinite)
          throw StateError('Plafond journalier non fini.');
        if (maxScale < scale) {
          scale = maxScale;
          limit = ActivityRedistributionLimitReason.dailyLimit;
          limitingDate = _civil(sorted[i].date);
        }
        if (adjustment < 0) {
          // Une marge de flottants inférieure à 1e-9 ne doit pas
          // rendre une journée initialement réalisable infaisable.
          final minScale = math.max(0.0, reference[i] - minimum) / -adjustment;
          if (!minScale.isFinite)
            throw StateError('Plafond nutritionnel non fini.');
          if (minScale < scale) {
            scale = minScale;
            limit = ActivityRedistributionLimitReason.minimumCalories;
            limitingDate = _civil(sorted[i].date);
          }
        }
      }
    }
    scale = scale.clamp(0.0, 1.0).toDouble();
    final results = <ActivityRedistributionDay>[];
    for (var i = 0; i < 7; i++) {
      final calories = reference[i] + scale * delta[i];
      if (!calories.isFinite || calories <= 0) {
        throw StateError('Objectif calorique journalier invalide.');
      }
      final macroResult = macroCalculator.calculate(
        weightKg: weightKg,
        targetCalories: calories,
        goalType: goalType,
      );
      if ((macroResult.status == MacroCalculationStatus.invalid) !=
          (macroResult.macros == null)) {
        throw StateError('Statut et objectifs macro incohérents.');
      }
      results.add(
        ActivityRedistributionDay(
          date: _civil(sorted[i].date),
          referenceCalories: reference[i],
          plannedCalories: calories,
          activityScore: scores[i],
          macroStatus: macroResult.status,
          targetMacros: macroResult.macros,
          macroIssues: macroResult.issues,
        ),
      );
    }
    final totalPlanned = results.fold<double>(
      0,
      (a, b) => a + b.plannedCalories,
    );
    if ((totalReference - totalPlanned).abs() >
        math.max(1e-7, totalReference.abs() * 1e-12)) {
      throw StateError(
        'La redistribution ne conserve pas le budget hebdomadaire.',
      );
    }
    return NutritionActivityRedistributionResult(
      days: results,
      totalReferenceCalories: totalReference,
      totalPlannedCalories: totalPlanned,
      requestedScale: requestedScale,
      appliedScale: scale,
      redistributionLimitedBy: limit,
      limitingDate: limitingDate,
    );
  }
}
