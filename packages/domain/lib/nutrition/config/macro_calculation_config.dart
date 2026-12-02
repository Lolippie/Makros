import 'nutrition_target_distribution_config.dart';

class MacroCalculationConfig {
  /// Coefficients protéines / lipides par objectif. Source unique, partagée
  /// avec la distribution hebdomadaire (NutritionTargetDistributionService),
  /// pour que le minimum calorique et les cibles planifiées concordent.
  final NutritionTargetDistributionConfig recommendations;
  final double carbohydrateWarningPerKg;
  final double calorieTolerance;

  const MacroCalculationConfig({
    this.recommendations = const NutritionTargetDistributionConfig(),
    this.calorieTolerance = 0.001,
    this.carbohydrateWarningPerKg = 1.0,
  });
}
