import 'nutrition_calculation_result.dart';
import 'nutrition_target_distribution_result.dart';

/// Résultat d'un planning hebdomadaire. Les journées sont exposées par
/// [distribution] et restent immuables.
class NutritionPlanningResult {
  const NutritionPlanningResult({
    required this.calculation,
    required this.distribution,
    required this.usesTransition,
  });

  final NutritionCalculationResult calculation;
  final NutritionTargetDistributionResult distribution;
  final bool usesTransition;

  bool get isFeasible => distribution.isFeasible;
  List<DailyNutritionTarget> get days => distribution.days;
  double get weeklyEnergyBudgetKcal => distribution.weeklyEnergyBudgetKcal;
}
