import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

class ItemAlternatives {
  const ItemAlternatives({required this.item, required this.local});

  final ShoppingItem item;

  /// Aliments déjà connus (favoris, garde-manger, journal récent, aliments
  /// enregistrés au nom proche), classés. Open Food Facts :
  /// [ShoppingAlternativesService.searchOnline].
  final List<FoodAlternative> local;
}

class ItemReplacement {
  const ItemReplacement({
    required this.item,
    required this.changedPlans,
    required this.unconvertedPlans,
    required this.recipePlans,
    this.caloriesDeltaKcal = 0,
  });

  /// Écart de calories des repas prévus modifiés (remplaçant − original) :
  /// la macro principale est conservée, pas forcément les calories.
  final double caloriesDeltaKcal;

  /// Article remplacé, enregistré.
  final ShoppingItem item;

  /// Repas prévus de la période passés au remplaçant, enregistrés.
  final List<PlannedMeal> changedPlans;

  /// Repas où l'aliment est resté : portions de taille inconnue.
  final List<PlannedMeal> unconvertedPlans;

  /// Repas prévus dont la recette utilise l'aliment : recette inchangée.
  final List<PlannedMeal> recipePlans;
}

/// Alternatives à un article de courses (SHOP-06, décisions du
/// 20 décembre 2026) : local d'abord, Open Food Facts à la demande ; le
/// remplacement s'applique à la liste et aux repas prévus de sa période.
class ShoppingAlternativesService {
  ShoppingAlternativesService({
    required this.shopping,
    required this.plans,
    required this.recipes,
    required this.foods,
    required this.favorites,
    required this.pantry,
    required this.meals,
    required this.newId,
    this.openFoodFacts,
    this.clock = systemClock,
  });

  final ShoppingRepository shopping;
  final PlannedMealRepository plans;
  final RecipeRepository recipes;
  final FoodRepository foods;
  final FavoriteRepository favorites;
  final PantryRepository pantry;
  final MealRepository meals;
  final String Function() newId;
  final OpenFoodFactsService? openFoodFacts;
  final Clock clock;

  /// Journal parcouru pour les aliments récents.
  static const recentDays = 60;

  Future<ItemAlternatives> alternatives(
    String userId,
    String listId,
    String itemId, {
    required DateTime today,
  }) async {
    final (_, item) = await _item(userId, listId, itemId);
    final macros = item.macrosPer100;
    if (macros == null) return ItemAlternatives(item: item, local: const []);
    final day = civilDay(today);
    final named = [
      for (final word in _keywords(item.name))
        ...await foods.search(userId, word),
    ];
    final recent = recentFoods(
      await meals.mealsBetween(
        userId,
        day.subtract(const Duration(days: recentDays)),
        day,
      ),
      limit: 100,
    );
    final candidates = [
      for (final f in await favorites.foods(userId)) f.toFood(),
      for (final p in await pantry.items(userId))
        Food(
          id: p.foodId,
          name: p.foodName,
          macros: p.macrosPer100,
          nutritionBasis: p.nutritionBasis,
          servingSize: p.servingSize,
        ),
      for (final r in recent)
        Food(
          id: r.lastItem.foodId,
          name: r.lastItem.foodName,
          macros: r.lastItem.macrosPer100,
          nutritionBasis: r.lastItem.nutritionBasis,
          servingSize: r.lastItem.servingSize,
        ),
      ...named,
    ];
    return ItemAlternatives(
      item: item,
      local: foodAlternatives(
        originalFoodId: item.foodId!,
        macrosPer100: macros,
        nutritionBasis: item.nutritionBasis,
        category: named
            .where((f) => f.id == item.foodId)
            .firstOrNull
            ?.foodCategory,
        candidates: candidates,
      ),
    );
  }

  /// Recherche Open Food Facts (le produit choisi se lit ensuite avec
  /// `OpenFoodFactsService.lookupBarcode`). Hors ligne ou sans service :
  /// résultats locaux seulement.
  Future<FoodSearchResult> searchOnline(String userId, String query) async {
    final off = openFoodFacts;
    if (off == null) {
      return FoodSearchResult(
        local: await foods.search(userId, query),
        online: const [],
      );
    }
    return (await off.search(userId, query)).result;
  }

  /// Remplace l'article par [replacement] dans la liste, puis dans les
  /// aliments libres des repas prévus non mangés de la période de la liste.
  Future<ItemReplacement> replace(
    String userId,
    String listId,
    String itemId,
    Food replacement,
  ) async {
    final (list, item) = await _item(userId, listId, itemId);
    final now = clock();
    final replaced = replaceShoppingItem(item, replacement, now: now);
    await shopping.saveList(
      ShoppingList(
        id: list.id,
        userId: list.userId,
        name: list.name,
        description: list.description,
        fromDate: list.fromDate,
        toDate: list.toDate,
        items: [for (final i in list.items) i.id == itemId ? replaced : i],
        createdAt: list.createdAt,
        updatedAt: now,
      ),
    );

    final from = list.fromDate;
    final to = list.toDate;
    if (from == null || to == null) {
      return ItemReplacement(
        item: replaced,
        changedPlans: const [],
        unconvertedPlans: const [],
        recipePlans: const [],
      );
    }
    final period = await plans.plansBetween(userId, from, to);
    final result = replaceInPlannedMeals(
      period,
      originalFoodId: item.foodId!,
      replacement: replacement,
      newId: newId,
      now: now,
    );
    for (final plan in result.changed) {
      await plans.savePlan(plan);
    }
    final usingRecipes = {
      for (final r in await recipes.recipes(userId))
        if (r.ingredients.any((i) => i.foodId == item.foodId)) r.id,
    };
    return ItemReplacement(
      item: replaced,
      changedPlans: result.changed,
      unconvertedPlans: result.unconverted,
      recipePlans: [
        for (final p in period)
          if (!p.isEaten && usingRecipes.contains(p.recipeId)) p,
      ],
      caloriesDeltaKcal: result.caloriesDeltaKcal,
    );
  }

  Future<(ShoppingList, ShoppingItem)> _item(
    String userId,
    String listId,
    String itemId,
  ) async {
    final list = await shopping.list(userId, listId);
    if (list == null) throw StateError('Liste $listId introuvable.');
    final item = list.items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) throw StateError('Article $itemId introuvable.');
    return (list, item);
  }

  /// Mots significatifs du nom, 3 au plus (« Blanc de poulet » →
  /// « Blanc », « poulet »).
  static Iterable<String> _keywords(String name) =>
      name.split(RegExp(r'[\s,;/()-]+')).where((w) => w.length >= 3).take(3);
}
