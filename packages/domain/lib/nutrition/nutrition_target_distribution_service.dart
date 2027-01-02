import 'dart:math';

import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

import 'config/nutrition_target_distribution_config.dart';
import 'nutrition_recommendation_service.dart';
import 'results/macro_calculation_result.dart';
import 'results/nutrition_target_distribution_result.dart';

/// Distribue 7 jours civils. Les caloriesForDate sont les calories moyennes
/// applicables à chaque date (transition incluse), avec la moyenne des séances
/// déjà intégrée si elles proviennent de NutritionCalculatorService.
///
/// La dépense de chaque séance remplace cette moyenne, elle ne s'y ajoute pas.
/// Une modulation high/low carb redistribue ensuite uniquement de l'énergie
/// glucidique, sans changer les totaux hebdomadaires.
///
/// Aucun jour ne descend sous minimumCaloriesKcal (plancher de santé) à cause
/// de cette redistribution. Sans variesWithSport, rien n'est redistribué :
/// chaque jour reçoit ses calories moyennes.
class NutritionTargetDistributionService {
  const NutritionTargetDistributionService({
    this.recommendations = const NutritionRecommendationService(),
  });

  final NutritionRecommendationService recommendations;

  NutritionTargetDistributionResult distribute({
    required DateTime weekStart,
    required double weightKg,
    required NutritionGoalType goal,
    required MacroDistributionPreferences preferences,
    required List<PlannedActiveDay> plannedDays,
    required double Function(DateTime date) caloriesForDate,
    required double Function(PlannedActiveDay day) exerciseCaloriesForDay,
    double minimumCaloriesKcal = 0,
    bool variesWithSport = true,
  }) {
    _positive(weightKg, 'weightKg');
    _nonNegative(minimumCaloriesKcal, 'minimumCaloriesKcal');
    preferences.validate();
    final recommendation = recommendations.resolve(
      goal: goal,
      preferences: preferences,
    );
    final start = civilDay(weekStart);
    if (start.weekday != DateTime.monday) {
      throw ArgumentError.value(
        weekStart,
        'weekStart',
        'Le début de semaine doit être un lundi civil.',
      );
    }
    final byDate = <DateTime, PlannedActiveDay>{};
    for (final day in plannedDays) {
      final date = civilDay(day.date);
      final offset = date.difference(start).inDays;
      if (offset < 0 || offset >= 7) {
        throw ArgumentError('Activité hors de la semaine demandée.');
      }
      if (byDate.containsKey(date)) {
        throw ArgumentError('Deux entrées pour le même jour civil.');
      }
      byDate[date] = day;
    }

    final dates = List.generate(7, (i) => start.add(Duration(days: i)));
    final activity = <bool>[];
    final exercise = <double>[];
    final base = <double>[];
    for (final date in dates) {
      final day = byDate[date];
      final active = day?.hasActivity ?? false;
      activity.add(active);
      final sport = active ? exerciseCaloriesForDay(day!) : 0.0;
      _nonNegative(sport, 'exerciseCaloriesForDay');
      exercise.add(sport);
      final calories = caloriesForDate(date);
      _positive(calories, 'caloriesForDate');
      base.add(calories);
    }

    final totalExercise = _sum(exercise, 'weeklyExerciseCalories');
    final averageExercise = totalExercise / 7;
    _nonNegative(averageExercise, 'averageExercise');
    final protein = recommendation.proteinGramsPerKg * weightKg;
    final fat = recommendation.fatGramsPerKg * weightKg;
    _positive(protein, 'proteinGrams');
    _positive(fat, 'fatGrams');
    final fixedCalories = 4 * protein + 9 * fat;
    _positive(fixedCalories, 'fixedMacroCalories');
    // Ce qu'un jour garde toujours : protéines, lipides et plancher de santé.
    final keptCalories = max(fixedCalories, minimumCaloriesKcal);
    final carbAmplitude = variesWithSport
        ? preferences.carbCyclingAmplitudePercentage
        : 0.0;
    final weeklyBudget = _sum(base, 'weeklyEnergyBudget');
    final issues = <NutritionDistributionIssue>{};

    // Règle A2 — journées déjà insuffisantes avant toute redistribution.
    final insufficientReference = [
      for (final calories in base) calories < fixedCalories,
    ];

    // 1. Redistribution sportive à somme nulle : chaque séance remplace la
    // moyenne hebdomadaire. Un coefficient global unique la réduit si besoin.
    final shift = [
      for (final value in exercise)
        variesWithSport ? value - averageExercise : 0.0,
    ];
    var exerciseScale = 1.0;
    for (var i = 0; i < 7; i++) {
      if (shift[i] >= -_shiftEpsilon) continue;
      if (insufficientReference[i]) {
        // Une journée insuffisante ne finance jamais une autre journée.
        exerciseScale = 0;
        break;
      }
      final maxScale = (base[i] - keptCalories) / -shift[i];
      if (!maxScale.isFinite) {
        throw StateError('Plafond de redistribution sportive non fini.');
      }
      if (maxScale < exerciseScale) exerciseScale = maxScale;
    }
    exerciseScale = exerciseScale.clamp(0.0, 1.0).toDouble();
    if (exerciseScale < 1 && shift.any((v) => v.abs() > _shiftEpsilon)) {
      issues.add(NutritionDistributionIssue.exerciseRedistributionLimited);
    }

    final dailyEnergy = <double>[];
    final carbsEnergy = <double>[];
    for (var i = 0; i < 7; i++) {
      final energy = base[i] + exerciseScale * shift[i];
      if (!energy.isFinite || energy <= 0) {
        throw StateError('dailyEnergy : valeur numériquement invalide.');
      }
      var remaining = energy - fixedCalories;
      // Le coefficient limite exactement une journée au minimum : seule une
      // dérive flottante peut alors rendre la réserve infimement négative.
      if (!insufficientReference[i] &&
          remaining < 0 &&
          remaining > -_numericalTolerance(fixedCalories)) {
        remaining = 0;
      }
      dailyEnergy.add(energy);
      carbsEnergy.add(remaining);
    }

    // 2. Modulation des glucides : les jours de repos cèdent de l'énergie
    // glucidique aux jours actifs. La modulation de 20 % est un choix produit.
    final activeCount = activity.where((value) => value).length;
    final restCount = 7 - activeCount;
    final activeFraction = activeCount / 7;
    final hasContrast = activeCount > 0 && restCount > 0;
    if (!hasContrast && carbAmplitude > 0) {
      issues.add(NutritionDistributionIssue.noCarbCyclingContrast);
    }
    final feasibleCarbs = [
      for (final value in carbsEnergy)
        if (value >= 0) value,
    ];
    var transfer = 0.0;
    if (hasContrast && feasibleCarbs.isNotEmpty && carbAmplitude > 0) {
      final minimumCarbEnergy = feasibleCarbs.reduce((a, b) => a < b ? a : b);
      transfer = minimumCarbEnergy * (carbAmplitude / 100);
      final restDays = [
        for (var i = 0; i < 7; i++)
          if (!activity[i]) i,
      ];
      if (restDays.any((i) => carbsEnergy[i] < 0)) {
        // Un jour de repos insuffisant perdrait encore des calories (A2).
        transfer = 0;
        issues.add(NutritionDistributionIssue.carbCyclingAmplitudeLimited);
      } else {
        // Le prélèvement d'un jour de repos ne dépasse pas sa propre réserve.
        final restCapacity = restDays
            .map((i) => max(0.0, dailyEnergy[i] - keptCalories))
            .map((reserve) => reserve / activeFraction)
            .reduce(min);
        if (transfer > restCapacity) {
          transfer = restCapacity;
          issues.add(NutritionDistributionIssue.carbCyclingAmplitudeLimited);
        }
      }
    }
    _nonNegative(transfer, 'carbTransfer');

    final days = <DailyNutritionTarget>[];
    for (var i = 0; i < 7; i++) {
      final delta = transfer * ((activity[i] ? 1.0 : 0.0) - activeFraction);
      if (!delta.isFinite) {
        throw StateError('Transfert glucidique : dépassement numérique.');
      }
      final adjustedCarbEnergy = carbsEnergy[i] + delta;
      final dayIssues = <NutritionDistributionIssue>[];
      if (adjustedCarbEnergy < 0) {
        // Journée insuffisante : visible, sans grammes ni macros négatives.
        final calories = dailyEnergy[i] + delta;
        _positive(calories, 'finalDailyCalories');
        dayIssues.add(NutritionDistributionIssue.insufficientCaloriesForMacros);
        issues.add(NutritionDistributionIssue.insufficientCaloriesForMacros);
        days.add(
          DailyNutritionTarget(
            date: dates[i],
            hasActivity: activity[i],
            exerciseCaloriesKcal: exercise[i],
            referenceCaloriesKcal: base[i],
            caloriesKcal: calories,
            macroStatus: MacroCalculationStatus.invalid,
            proteinGrams: null,
            fatGrams: null,
            carbohydrateGrams: null,
            issues: dayIssues,
          ),
        );
        continue;
      }
      final finalCalories = fixedCalories + adjustedCarbEnergy;
      _positive(finalCalories, 'finalDailyCalories');
      final fatShare = 9 * fat / finalCalories;
      if (fatShare < 0.20 || fatShare > 0.35) {
        dayIssues.add(NutritionDistributionIssue.unrealisticFatEnergyShare);
        issues.add(NutritionDistributionIssue.unrealisticFatEnergyShare);
      }
      days.add(
        DailyNutritionTarget(
          date: dates[i],
          hasActivity: activity[i],
          exerciseCaloriesKcal: exercise[i],
          referenceCaloriesKcal: base[i],
          caloriesKcal: finalCalories,
          macroStatus: dayIssues.isEmpty
              ? MacroCalculationStatus.valid
              : MacroCalculationStatus.warning,
          proteinGrams: protein,
          fatGrams: fat,
          carbohydrateGrams: adjustedCarbEnergy / 4,
          issues: dayIssues,
        ),
      );
    }
    final actualWeekly = _sum(days.map((d) => d.caloriesKcal), 'actualWeekly');
    final tolerance = 1e-10 * (weeklyBudget > 1 ? weeklyBudget : 1);
    if ((actualWeekly - weeklyBudget).abs() > tolerance) {
      throw StateError('Conservation énergétique hebdomadaire non respectée.');
    }
    return NutritionTargetDistributionResult(
      days: days,
      issues: issues.toList(),
      appliedRecommendation: recommendation,
      mode: preferences.mode,
      weeklyEnergyBudgetKcal: weeklyBudget,
      exerciseRedistributionScale: exerciseScale,
    );
  }

  static const double _shiftEpsilon = 1e-12;

  static double _numericalTolerance(double reference) =>
      1e-9 * (reference.abs() > 1 ? reference.abs() : 1);

  double _sum(Iterable<double> values, String label) {
    var result = 0.0;
    for (final value in values) {
      result += value;
      if (!result.isFinite) {
        throw StateError('$label : dépassement numérique.');
      }
    }
    return result;
  }

  void _positive(double value, String label) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError('$label doit être fini et strictement positif.');
    }
  }

  void _nonNegative(double value, String label) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError('$label doit être fini et positif ou nul.');
    }
  }
}
