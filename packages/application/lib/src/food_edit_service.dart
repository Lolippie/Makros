import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

/// Correction d'un aliment enregistré.
///
/// Les copies qui servent encore suivent : favori, garde-manger, plats
/// enregistrés et repas prévus à partir d'aujourd'hui. Les repas mangés
/// gardent leurs valeurs figées.
class FoodEditService {
  FoodEditService({
    required this.foods,
    required this.favorites,
    required this.recipes,
    required this.plans,
    required this.pantry,
  });

  final FoodRepository foods;
  final FavoriteRepository favorites;
  final RecipeRepository recipes;
  final PlannedMealRepository plans;
  final PantryRepository pantry;

  /// Repas prévus corrigés : aussi loin que l'on prévoit en pratique.
  static const plannedDays = 366;

  /// Remplace [previous] par [food] (même identifiant). Rend l'annulation.
  Future<Future<void> Function()> update(
    String userId, {
    required Food previous,
    required Food food,
    required DateTime today,
  }) async {
    if (previous.id != food.id) {
      throw ArgumentError('La correction garde l’identifiant de l’aliment.');
    }
    bool uses(List<MealItem> items) => items.any((i) => i.foodId == food.id);
    List<MealItem> corrected(List<MealItem> items) => [
      for (final i in items) i.foodId == food.id ? _corrected(i, food) : i,
    ];

    final favorite = (await favorites.foods(
      userId,
    )).where((f) => f.foodId == food.id).firstOrNull;
    final stock = await pantry.item(userId, food.id);
    final dishes = [
      for (final r in await recipes.recipes(userId))
        if (uses(r.ingredients)) r,
    ];
    final planned = [
      for (final p in await plans.plansBetween(
        userId,
        today,
        today.add(const Duration(days: plannedDays)),
      ))
        if (!p.isEaten && uses(p.items)) p,
    ];

    await foods.updateFood(food);
    if (favorite != null) {
      await favorites.addFood(
        FavoriteFood.fromFood(
          userId: userId,
          food: food,
          now: favorite.createdAt,
        ),
      );
    }
    if (stock != null) await pantry.setItem(_stock(stock, food));
    for (final r in dishes) {
      await recipes.saveRecipe(
        Recipe(
          id: r.id,
          userId: r.userId,
          name: r.name,
          description: r.description,
          ingredients: corrected(r.ingredients),
          steps: r.steps,
          servings: r.servings,
          createdAt: r.createdAt,
          updatedAt: r.updatedAt,
        ),
      );
    }
    for (final p in planned) {
      await plans.savePlan(
        PlannedMeal(
          id: p.id,
          userId: p.userId,
          date: p.date,
          type: p.type,
          name: p.name,
          recipeId: p.recipeId,
          recipeServings: p.recipeServings,
          items: corrected(p.items),
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
        ),
      );
    }
    return () async {
      await foods.updateFood(previous);
      if (favorite != null) await favorites.addFood(favorite);
      if (stock != null) await pantry.setItem(stock);
      for (final r in dishes) {
        await recipes.saveRecipe(r);
      }
      for (final p in planned) {
        await plans.savePlan(p);
      }
    };
  }

  static QuantityUnit? _unit(QuantityUnit unit, Food food) =>
      unit == QuantityUnit.serving && food.servingSize != null ? unit : null;

  static MealItem _corrected(MealItem item, Food food) => MealItem.fromFood(
    id: item.id,
    food: food,
    quantity: item.quantity,
    unit: _unit(item.unit, food),
  );

  static PantryItem _stock(PantryItem item, Food food) => PantryItem.fromFood(
    userId: item.userId,
    food: food,
    unit: _unit(item.unit, food),
    availableQuantity: item.availableQuantity,
    now: item.createdAt,
  );
}
