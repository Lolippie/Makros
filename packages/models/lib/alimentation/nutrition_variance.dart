import 'macros.dart';

class NutritionVariance {
  final Macros target;
  final Macros consumed;

  const NutritionVariance({required this.target, required this.consumed});

  Macros get difference => Macros(
    calories: consumed.calories - target.calories,
    protein: consumed.protein - target.protein,
    carbohydrates: consumed.carbohydrates - target.carbohydrates,
    fat: consumed.fat - target.fat,
    fiber: consumed.fiber == null || target.fiber == null
        ? null
        : consumed.fiber! - target.fiber!,
  );

  // L'atteinte des objectifs (fourchettes, minimums, jour en cours) est
  // évaluée par DailyNutritionGoalEvaluator, pas par une comparaison « ≥ ».
}
