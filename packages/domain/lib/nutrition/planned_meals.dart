import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Macros prévues d'un repas : aliments libres + portions de la recette.
/// Null si la recette prévue manque (supprimée, pas encore synchronisée)
/// ou ne correspond pas : on ne compte pas un repas à moitié.
Macros? plannedMealMacros(PlannedMeal plan, {Recipe? recipe}) {
  var total = plan.items.fold(Macros.zero, (sum, item) => sum + item.macros);
  if (plan.recipeId != null) {
    final perServing = _matching(plan, recipe)?.macrosPerServing;
    if (perServing == null) return null;
    total = total + perServing * plan.recipeServings!;
  }
  return total;
}

/// « Marquer comme mangé » : repas du journal copié du plan.
///
/// Les ingrédients de la recette sont mis à l'échelle des portions prévues
/// puis figés, comme les aliments libres : modifier la recette ou le plan
/// ensuite ne change plus ce repas. [newItemId] fournit un identifiant par
/// ingrédient copié.
Meal mealFromPlan(
  PlannedMeal plan, {
  Recipe? recipe,
  required String mealId,
  required String Function() newItemId,
  required DateTime now,
}) {
  final items = <MealItem>[];
  if (plan.recipeId != null) {
    final source = _matching(plan, recipe);
    if (source == null || source.servings <= 0) {
      throw ArgumentError('Recette ${plan.recipeId} introuvable ou invalide.');
    }
    final factor = plan.recipeServings! / source.servings;
    for (final ingredient in source.ingredients) {
      items.add(_copy(ingredient, newItemId(), scale: factor));
    }
  }
  for (final item in plan.items) {
    items.add(_copy(item, newItemId()));
  }
  return Meal(
    id: mealId,
    userId: plan.userId,
    date: plan.date,
    type: plan.type,
    recipeId: plan.recipeId,
    name: plan.name ?? recipe?.name,
    items: items,
    createdAt: now,
    updatedAt: now,
  );
}

/// Journée prévue comparée à sa cible figée.
class PlannedDayResult {
  const PlannedDayResult({
    required this.date,
    required this.planned,
    required this.unresolvedPlanIds,
    required this.target,
  });

  final DateTime date;

  /// Somme des repas prévus dont les macros sont connues.
  final Macros planned;

  /// Repas prévus non comptés (recette manquante) : total incomplet.
  final List<String> unresolvedPlanIds;

  /// Cible figée du jour ; null si aucune n'a été enregistrée.
  final DailyTargetSnapshot? target;

  bool get isComplete => unresolvedPlanIds.isEmpty;

  /// Écart prévu − cible (ex. protéines à −30 : il en manque 30 g).
  /// Null sans cible ou pour un jour invalide (règle A2).
  NutritionVariance? get variance {
    final macros = target?.target;
    return macros == null
        ? null
        : NutritionVariance(target: macros, consumed: planned);
  }
}

/// Compare les repas prévus d'un jour à sa cible figée. [recipes] : recettes
/// par identifiant (celles des plans du jour suffisent).
PlannedDayResult planDay({
  required DateTime date,
  required List<PlannedMeal> plans,
  required Map<String, Recipe> recipes,
  DailyTargetSnapshot? target,
}) {
  final day = civilDay(date);
  if (target != null && target.date != day) {
    throw ArgumentError('La cible ne correspond pas au jour.');
  }
  var planned = Macros.zero;
  final unresolved = <String>[];
  for (final plan in plans) {
    if (plan.date != day) {
      throw ArgumentError('Repas prévu ${plan.id} hors du jour.');
    }
    final recipeId = plan.recipeId;
    final macros = plannedMealMacros(
      plan,
      recipe: recipeId == null ? null : recipes[recipeId],
    );
    if (macros == null) {
      unresolved.add(plan.id);
    } else {
      planned = planned + macros;
    }
  }
  return PlannedDayResult(
    date: day,
    planned: planned,
    unresolvedPlanIds: unresolved,
    target: target,
  );
}

Recipe? _matching(PlannedMeal plan, Recipe? recipe) =>
    recipe != null && recipe.id == plan.recipeId ? recipe : null;

MealItem _copy(MealItem item, String id, {double scale = 1}) => MealItem(
  id: id,
  foodId: item.foodId,
  foodName: item.foodName,
  nutritionBasis: item.nutritionBasis,
  macrosPer100: item.macrosPer100,
  quantity: item.quantity * scale,
  unit: item.unit,
  servingSize: item.servingSize,
  secondaryPer100: item.secondaryPer100,
);
