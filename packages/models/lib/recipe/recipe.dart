import '../alimentation/macros.dart';
import '../alimentation/meal_item.dart';
import 'recipe_step.dart';

/// Ensemble d'ingrédients assemblés en un plat, ajoutable à un [Meal].
///
/// Les étapes sont facultatives : une recette sans étapes sert de « repas
/// type » réutilisable (MEAL-01). Modifier une recette ne modifie jamais
/// les repas déjà consommés (leurs ingrédients sont des copies figées).
class Recipe {
  final String id;
  final String userId;
  final String name;
  final String? description;

  final List<MealItem> ingredients;

  /// Préparation (facultative).
  final List<RecipeStep> steps;

  /// Nombre de portions produites par la recette.
  final int servings;

  final DateTime createdAt;
  final DateTime updatedAt;

  const Recipe({
    required this.id,
    required this.userId,
    required this.name,
    this.description,
    required this.ingredients,
    this.steps = const [],
    this.servings = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get hasPreparation => steps.isNotEmpty;

  Macros get totalMacros =>
      ingredients.fold(Macros.zero, (total, item) => total + item.macros);

  /// Valeurs d'une portion ; null si le nombre de portions est invalide.
  Macros? get macrosPerServing =>
      servings > 0 ? totalMacros * (1 / servings) : null;
}
