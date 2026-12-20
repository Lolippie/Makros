import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

class QuickAddSuggestions {
  const QuickAddSuggestions({
    required this.favoriteFoods,
    required this.favoriteRecipes,
    required this.recents,
  });

  final List<FavoriteFood> favoriteFoods;

  /// Recettes favorites encore existantes.
  final List<Recipe> favoriteRecipes;
  final List<RecentFood> recents;
}

/// Saisie rapide dans le journal : favoris (FOOD-04, MEAL-04), récents et
/// réutilisation d'un repas (LOG-07).
class QuickAddService {
  QuickAddService({
    required this.favorites,
    required this.foods,
    required this.meals,
    required this.recipes,
    required this.newId,
    this.clock = systemClock,
  });

  final FavoriteRepository favorites;
  final FoodRepository foods;
  final MealRepository meals;
  final RecipeRepository recipes;
  final String Function() newId;
  final Clock clock;

  /// Période des aliments récents.
  static const recentDays = 30;

  /// [today] : jour civil local de l'utilisateur (l'horloge est en UTC : entre
  /// minuit et 1 h ou 2 h, en France, elle donnerait encore la veille).
  Future<QuickAddSuggestions> suggestions(
    String userId, {
    required DateTime today,
  }) async {
    final journal = await meals.mealsBetween(
      userId,
      today.subtract(const Duration(days: recentDays - 1)),
      today,
    );
    final byId = {for (final r in await recipes.recipes(userId)) r.id: r};
    return QuickAddSuggestions(
      favoriteFoods: await favorites.foods(userId),
      favoriteRecipes: [
        for (final f in await favorites.recipes(userId))
          if (byId[f.recipeId] case final recipe?) recipe,
      ],
      recents: recentFoods(journal),
    );
  }

  /// Recherche locale, favoris en tête. Un favori absent de la base locale
  /// (cache Open Food Facts d'un autre appareil) est ajouté depuis sa copie.
  Future<List<Food>> search(String userId, String query) async {
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return const [];
    final local = await foods.search(userId, query);
    final localIds = {for (final f in local) f.id};
    final favs = await favorites.foods(userId);
    return favoritesFirst(
      [
        for (final f in favs)
          if (!localIds.contains(f.foodId) &&
              f.foodName.toLowerCase().contains(text))
            f.toFood(),
        ...local,
      ],
      {for (final f in favs) f.foodId},
    );
  }

  /// Copie [meal] vers [date] et [type] dans le journal, valeurs d'origine.
  Future<Meal> reuseMeal(
    Meal meal, {
    required DateTime date,
    required MealType type,
  }) async {
    final copy = copyMeal(
      meal,
      mealId: newId(),
      date: date,
      type: type,
      newItemId: newId,
      now: clock(),
    );
    await meals.saveMeal(copy);
    return copy;
  }
}
