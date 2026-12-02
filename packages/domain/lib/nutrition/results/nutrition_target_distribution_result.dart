import 'package:makros_models/models.dart';

import '../config/nutrition_target_distribution_config.dart';
import 'macro_calculation_result.dart';

enum NutritionDistributionIssue {
  /// Au moins une journée ne couvre pas les protéines et lipides fixes.
  insufficientCaloriesForMacros,

  /// Part énergétique des lipides hors de la plage 20–35 %.
  unrealisticFatEnergyShare,
  noCarbCyclingContrast,
  carbCyclingAmplitudeLimited,

  /// La redistribution sportive a été réduite (coefficient < 1) pour qu'aucune
  /// journée faisable ne devienne insuffisante, ou neutralisée (coefficient 0)
  /// parce qu'une journée déjà insuffisante aurait perdu des calories.
  exerciseRedistributionLimited,
}

/// Cible d'une journée.
///
/// Règle A2 : une journée insuffisante reste dans le résultat avec
/// [macroStatus] `invalid` et des grammes `null` ; elle n'est jamais
/// dégradée davantage par la redistribution.
class DailyNutritionTarget {
  DailyNutritionTarget({
    required this.date,
    required this.hasActivity,
    required this.exerciseCaloriesKcal,
    required this.referenceCaloriesKcal,
    required this.caloriesKcal,
    required this.macroStatus,
    required this.proteinGrams,
    required this.fatGrams,
    required this.carbohydrateGrams,
    required List<NutritionDistributionIssue> issues,
  }) : issues = List.unmodifiable(issues) {
    final hasGrams =
        proteinGrams != null && fatGrams != null && carbohydrateGrams != null;
    final isInvalid = macroStatus == MacroCalculationStatus.invalid;
    if (hasGrams == isInvalid ||
        (!hasGrams &&
            (proteinGrams != null ||
                fatGrams != null ||
                carbohydrateGrams != null))) {
      throw ArgumentError(
        'Les grammes doivent être présents pour valid/warning et absents '
        'pour invalid.',
      );
    }
  }

  final DateTime date;
  final bool hasActivity;
  final double exerciseCaloriesKcal;

  /// Calories applicables avant redistribution (objectif ou transition).
  final double referenceCaloriesKcal;
  final double caloriesKcal;
  final MacroCalculationStatus macroStatus;
  final double? proteinGrams;
  final double? fatGrams;
  final double? carbohydrateGrams;
  final List<NutritionDistributionIssue> issues;

  bool get isFeasible => macroStatus != MacroCalculationStatus.invalid;

  /// Cible prête pour le bilan journalier (`PlannedActiveDay.targetMacros`),
  /// null pour une journée invalide. Les fibres ne sont pas planifiées ici.
  Macros? get targetMacros => isFeasible
      ? Macros(
          calories: caloriesKcal,
          protein: proteinGrams!,
          carbohydrates: carbohydrateGrams!,
          fat: fatGrams!,
        )
      : null;
}

class NutritionTargetDistributionResult {
  NutritionTargetDistributionResult({
    required List<DailyNutritionTarget> days,
    required List<NutritionDistributionIssue> issues,
    required this.appliedRecommendation,
    required this.mode,
    required this.weeklyEnergyBudgetKcal,
    required this.exerciseRedistributionScale,
  }) : days = List.unmodifiable(days),
       issues = List.unmodifiable(issues);

  final List<DailyNutritionTarget> days;
  final List<NutritionDistributionIssue> issues;
  final MacroRecommendation appliedRecommendation;
  final NutritionRecommendationMode mode;
  final double weeklyEnergyBudgetKcal;

  /// Part de la redistribution sportive appliquée : 1 = complète,
  /// 0 = neutralisée.
  final double exerciseRedistributionScale;

  /// Vrai si toutes les journées ont des macros réalisables.
  bool get isFeasible => days.every((day) => day.isFeasible);

  List<DailyNutritionTarget> get invalidDays =>
      days.where((day) => !day.isFeasible).toList(growable: false);

  double get weeklyCaloriesKcal =>
      days.fold(0.0, (sum, day) => sum + day.caloriesKcal);

  /// Sommes hebdomadaires de grammes : null si une journée est invalide.
  double? get weeklyProteinGrams => _sumGrams((day) => day.proteinGrams);
  double? get weeklyFatGrams => _sumGrams((day) => day.fatGrams);
  double? get weeklyCarbohydrateGrams =>
      _sumGrams((day) => day.carbohydrateGrams);

  double? _sumGrams(double? Function(DailyNutritionTarget) grams) {
    if (!isFeasible) return null;
    return days.fold<double>(0.0, (sum, day) => sum + grams(day)!);
  }
}
