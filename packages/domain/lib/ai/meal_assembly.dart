import 'dart:math' as math;

import 'package:makros_models/models.dart';

import '../nutrition/quantity_solver.dart';
import 'meal_response.dart';

/// Repas IA chiffré par l'app : l'IA propose le plat, le solveur calcule
/// les quantités et les macros à partir de vrais aliments.
class AssembledMeal {
  const AssembledMeal({
    required this.proposal,
    required this.plan,
    required this.solution,
    required this.unlinked,
  });

  final AiMealProposal proposal;

  /// Repas prévu (une portion), null si aucun ingrédient n'est relié.
  final PlannedMeal? plan;
  final QuantitySolverResult solution;

  /// Ingrédients sans aliment choisi : absents du calcul, à signaler.
  final List<AiIngredient> unlinked;
}

/// Facteur maximal d'ajustement d'un ingrédient par rapport à la quantité
/// suggérée par l'IA : le plat reste reconnaissable.
const maxAdjustFactor = 3.0;

/// Assemble [proposal] pour [target] (cible du créneau).
///
/// Chaque ingrédient est relié, dans l'ordre, à l'aliment choisi par
/// l'utilisateur dans [choices] (clé = index de l'ingrédient), sinon à son
/// article du garde-manger. Les ingrédients ajustables varient entre 0 et
/// [maxAdjustFactor] fois la suggestion (plafonnée par le stock connu) ;
/// les autres gardent la quantité suggérée. Un même aliment cité deux fois
/// n'est compté qu'une fois (première occurrence).
AssembledMeal assembleMeal({
  required String userId,
  required AiMealProposal proposal,
  required Macros target,
  required List<PantryItem> pantry,
  Map<int, Food> choices = const {},
  required String Function() newId,
  required DateTime now,
  QuantitySolverConfig config = const QuantitySolverConfig(),
}) {
  final byFood = {for (final p in pantry) p.foodId: p};
  final ingredients = <SolverIngredient>[];
  final unlinked = <AiIngredient>[];
  final used = <String>{};

  for (final (i, ai) in proposal.ingredients.indexed) {
    final food = choices[i];
    final stock = food != null ? byFood[food.id] : byFood[ai.pantryFoodId];
    final SolverIngredient? ingredient;
    if (food != null) {
      ingredient = _fromFood(food, ai, stock, config);
    } else if (stock != null) {
      ingredient = _fromPantry(stock, ai, config);
    } else {
      ingredient = null;
    }
    if (ingredient == null) {
      unlinked.add(ai);
    } else if (used.add(ingredient.foodId)) {
      ingredients.add(ingredient);
    }
  }

  final solution = solveQuantities(
    target: target,
    ingredients: ingredients,
    config: config,
  );
  final items = solution.toMealItems(newId);
  return AssembledMeal(
    proposal: proposal,
    plan: items.isEmpty
        ? null
        : PlannedMeal(
            id: newId(),
            userId: userId,
            date: proposal.date,
            type: proposal.type,
            name: proposal.name,
            items: items,
            createdAt: now,
            updatedAt: now,
          ),
    solution: solution,
    unlinked: unlinked,
  );
}

SolverIngredient _fromPantry(
  PantryItem item,
  AiIngredient ai,
  QuantitySolverConfig config,
) {
  final (min, max) = _bounds(
    ai,
    unit: item.unit,
    servingSize: item.servingSize,
    cap: _cap(item.unit, item.servingSize, item.availableQuantity, config),
  );
  return SolverIngredient.fromPantry(item, min: min, max: max, config: config);
}

SolverIngredient _fromFood(
  Food food,
  AiIngredient ai,
  PantryItem? stock,
  QuantitySolverConfig config,
) {
  // Une suggestion en pièces se compte en portions si l'aliment en a une.
  final unit = ai.unit == QuantityUnit.serving && food.servingSize != null
      ? QuantityUnit.serving
      : food.nutritionBasis.unit;
  final available = stock == null
      ? null
      : _convert(
          stock.availableQuantity,
          from: stock.unit,
          to: unit,
          servingSize: food.servingSize ?? stock.servingSize,
        );
  final (min, max) = _bounds(
    ai,
    unit: unit,
    servingSize: food.servingSize,
    cap: _cap(unit, food.servingSize, available, config),
  );
  return SolverIngredient(
    foodId: food.id,
    foodName: food.name,
    nutritionBasis: food.nutritionBasis,
    macrosPer100: food.macros,
    unit: unit,
    servingSize: food.servingSize,
    secondaryPer100: food.secondaryNutrients,
    min: min,
    max: max,
  );
}

/// Plafond dans [unit] : stock connu, sinon plafond par défaut.
double _cap(
  QuantityUnit unit,
  double? servingSize,
  double? available,
  QuantitySolverConfig config,
) =>
    available ??
    config.defaultMaxBaseQuantity /
        (unit == QuantityUnit.serving ? servingSize! : 1);

(double, double) _bounds(
  AiIngredient ai, {
  required QuantityUnit unit,
  required double? servingSize,
  required double cap,
}) {
  final suggested = _convert(
    ai.approxQuantity,
    from: ai.unit,
    to: unit,
    servingSize: servingSize,
  );
  // Suggestion inconvertible (pièce sans taille de portion) : libre.
  if (suggested == null || suggested <= 0) return (0, cap);
  if (!ai.adjustable) {
    final fixed = math.min(suggested, cap);
    return (fixed, fixed);
  }
  return (0, math.min(cap, suggested * maxAdjustFactor));
}

/// Conversion entre g/ml (assimilés) et portions.
double? _convert(
  double? quantity, {
  required QuantityUnit from,
  required QuantityUnit to,
  required double? servingSize,
}) {
  if (quantity == null) return null;
  final fromServing = from == QuantityUnit.serving;
  final toServing = to == QuantityUnit.serving;
  if (fromServing == toServing) return quantity;
  if (servingSize == null || servingSize <= 0) return null;
  return fromServing ? quantity * servingSize : quantity / servingSize;
}
