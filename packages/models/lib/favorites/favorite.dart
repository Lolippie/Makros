import '../alimentation/food.dart';
import '../alimentation/macros.dart';
import '../alimentation/quantity_unit.dart';

/// Aliment favori (FOOD-04), avec copie figée de la fiche : le cache Open
/// Food Facts n'étant pas synchronisé, le favori reste utilisable sur un
/// autre appareil (décision du 20 décembre 2026).
class FavoriteFood {
  FavoriteFood({
    required this.userId,
    required this.foodId,
    required this.foodName,
    this.nutritionBasis = NutritionBasis.per100g,
    required this.macrosPer100,
    this.servingSize,
    required this.createdAt,
    required this.updatedAt,
  }) {
    if (foodName.trim().isEmpty) throw ArgumentError('Favori sans nom.');
    final size = servingSize;
    if (size != null && !(size.isFinite && size > 0)) {
      throw ArgumentError.value(size, 'servingSize');
    }
  }

  factory FavoriteFood.fromFood({
    required String userId,
    required Food food,
    required DateTime now,
  }) => FavoriteFood(
    userId: userId,
    foodId: food.id,
    foodName: food.name,
    nutritionBasis: food.nutritionBasis,
    macrosPer100: food.macros,
    servingSize: food.servingSize,
    createdAt: now,
    updatedAt: now,
  );

  final String userId;
  final String foodId;
  final String foodName;
  final NutritionBasis nutritionBasis;
  final Macros macrosPer100;
  final double? servingSize;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Fiche utilisable pour composer un repas.
  Food toFood() => Food(
    id: foodId,
    name: foodName,
    macros: macrosPer100,
    nutritionBasis: nutritionBasis,
    servingSize: servingSize,
  );
}

/// Recette favorite (MEAL-04) : une simple marque, la recette étant déjà
/// synchronisée. Séparée de la recette pour qu'une étoile ne crée jamais de
/// conflit avec une modification de la recette sur un autre appareil.
class FavoriteRecipe {
  const FavoriteRecipe({
    required this.userId,
    required this.recipeId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String userId;
  final String recipeId;
  final DateTime createdAt;
  final DateTime updatedAt;
}
