import 'dart:math' as math;

import 'package:makros_models/models.dart';

import 'quantity_solver.dart';

/// Recette évaluée par rapport au garde-manger et à une cible de repas.
class FeasibleRecipe {
  const FeasibleRecipe({
    required this.recipe,
    required this.missing,
    required this.maxServings,
    required this.servings,
    required this.result,
  });

  final Recipe recipe;

  /// Ingrédients absents du garde-manger (à acheter), dans l'ordre de la
  /// recette.
  final List<MealItem> missing;

  /// Portions permises par les quantités disponibles connues (garde-manger) ;
  /// plafonné par [FeasibleRecipesConfig.defaultMaxServings].
  final double maxServings;

  /// Portions conseillées pour approcher la cible (0 si rien à combler).
  final double servings;

  /// Détail du solveur (macros obtenues, écart, statut).
  final QuantitySolverResult result;

  bool get isComplete => missing.isEmpty;

  /// Repas prévu pour cette recette aux portions conseillées.
  PlannedMeal toPlannedMeal({
    required String id,
    required DateTime date,
    required MealType type,
    required DateTime now,
  }) {
    if (servings <= 0) {
      throw StateError('Aucune portion à prévoir : rien à combler.');
    }
    return PlannedMeal(
      id: id,
      userId: recipe.userId,
      date: date,
      type: type,
      recipeId: recipe.id,
      recipeServings: servings,
      createdAt: now,
      updatedAt: now,
    );
  }
}

class FeasibleRecipesConfig {
  const FeasibleRecipesConfig({
    this.maxMissing = 1,
    this.defaultMaxServings = 3,
    this.solver = const QuantitySolverConfig(),
  });

  /// Ingrédients manquants tolérés (« à un ingrédient près »).
  final int maxMissing;

  /// Plafond de portions pour un repas : évite « 6 portions de lasagnes ».
  final double defaultMaxServings;
  final QuantitySolverConfig solver;
}

/// Recettes réalisables avec le garde-manger, portions ajustées à [target]
/// (en général `remainingForDay`).
///
/// - Un ingrédient est disponible si son aliment est dans le garde-manger ;
///   une quantité disponible connue limite les portions (comparaison en g ou
///   ml, quelle que soit l'unité de saisie).
/// - La recette est mise à l'échelle d'un bloc (portions, pas à pas d'une
///   demi-portion) : ses proportions ne sont jamais modifiées.
/// - Tri : recettes complètes d'abord, puis statut du solveur, puis écart
///   relatif sur les protéines et les calories.
/// - Recettes ignorées : plus de [FeasibleRecipesConfig.maxMissing]
///   manquants, sans portion valide, sans ingrédient, ou impossibles même
///   pour une demi-portion faute de stock.
List<FeasibleRecipe> feasibleRecipes({
  required List<Recipe> recipes,
  required List<PantryItem> pantry,
  required Macros target,
  FeasibleRecipesConfig config = const FeasibleRecipesConfig(),
}) {
  final stock = {for (final item in pantry) item.foodId: item};
  final out = <FeasibleRecipe>[];
  for (final recipe in recipes) {
    final perServing = recipe.macrosPerServing;
    if (perServing == null || recipe.ingredients.isEmpty) continue;
    if (recipe.ingredients.any((i) => !i.hasCompatibleUnit)) continue;

    final missing = [
      for (final i in recipe.ingredients)
        if (!stock.containsKey(i.foodId)) i,
    ];
    if (missing.length > config.maxMissing) continue;

    final maxServings = _maxServings(recipe, stock, config);
    if (maxServings < config.solver.servingStep) continue;

    final result = solveQuantities(
      target: target,
      ingredients: [
        SolverIngredient(
          foodId: recipe.id,
          foodName: recipe.name,
          // Une « portion » de recette : macros d'une portion pour 100 g
          // fictifs, de sorte qu'une unité = une portion.
          macrosPer100: perServing,
          unit: QuantityUnit.serving,
          servingSize: 100,
          max: maxServings,
        ),
      ],
      config: config.solver,
    );
    out.add(
      FeasibleRecipe(
        recipe: recipe,
        missing: List.unmodifiable(missing),
        maxServings: maxServings,
        servings: result.quantities.single.quantity,
        result: result,
      ),
    );
  }
  out.sort(_compare);
  return out;
}

double _maxServings(
  Recipe recipe,
  Map<String, PantryItem> stock,
  FeasibleRecipesConfig config,
) {
  var max = config.defaultMaxServings;
  for (final ingredient in recipe.ingredients) {
    final available = stock[ingredient.foodId]?.availableBaseQuantity;
    final perServing = ingredient.baseQuantity / recipe.servings;
    if (available == null || perServing <= 0) continue;
    max = math.min(max, available / perServing);
  }
  return max;
}

int _compare(FeasibleRecipe a, FeasibleRecipe b) {
  final byMissing = a.missing.length.compareTo(b.missing.length);
  if (byMissing != 0) return byMissing;
  final byStatus = _rank(a.result.status).compareTo(_rank(b.result.status));
  if (byStatus != 0) return byStatus;
  final byError = _error(a).compareTo(_error(b));
  if (byError != 0) return byError;
  return a.recipe.name.compareTo(b.recipe.name);
}

int _rank(SolverStatus status) => switch (status) {
  SolverStatus.onTarget => 0,
  SolverStatus.approximate => 1,
  SolverStatus.nothingLeft => 2,
};

double _error(FeasibleRecipe f) {
  final got = f.result.achieved;
  final want = f.result.target;
  double rel(double g, double w) => w <= 0 ? 0 : (g - w).abs() / w;
  return 2 * rel(got.protein, want.protein) + rel(got.calories, want.calories);
}
