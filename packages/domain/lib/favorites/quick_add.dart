import 'package:makros_core/makros_core.dart';
import 'package:makros_models/models.dart';

/// Aliment récemment mangé (LOG-07), tiré du journal.
class RecentFood {
  const RecentFood({
    required this.lastItem,
    required this.count,
    required this.lastEaten,
  });

  /// Dernière occurrence : valeurs figées et quantité, pour préremplir.
  final MealItem lastItem;

  /// Nombre de repas où l'aliment apparaît sur la période.
  final int count;

  /// Jour civil du dernier repas.
  final DateTime lastEaten;

  String get foodId => lastItem.foodId;

  Food toFood() => Food(
    id: lastItem.foodId,
    name: lastItem.foodName,
    macros: lastItem.macrosPer100,
    nutritionBasis: lastItem.nutritionBasis,
    servingSize: lastItem.servingSize,
  );
}

/// Aliments des [meals] (le journal d'une période, 30 jours par défaut
/// côté application), du plus fréquent au moins fréquent, puis du plus
/// récent. Calculé à la volée : rien n'est stocké (décision du 20 décembre
/// 2026).
List<RecentFood> recentFoods(List<Meal> meals, {int limit = 20}) {
  final ordered = [...meals]
    ..sort((a, b) {
      final byDay = a.date.compareTo(b.date);
      return byDay != 0 ? byDay : a.createdAt.compareTo(b.createdAt);
    });
  final last = <String, (MealItem, DateTime)>{};
  final count = <String, int>{};
  for (final meal in ordered) {
    final seen = <String>{};
    for (final item in meal.items) {
      last[item.foodId] = (item, civilDay(meal.date));
      if (seen.add(item.foodId))
        count[item.foodId] = (count[item.foodId] ?? 0) + 1;
    }
  }
  final result =
      [
        for (final MapEntry(key: id, value: (item, day)) in last.entries)
          RecentFood(lastItem: item, count: count[id]!, lastEaten: day),
      ]..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : b.lastEaten.compareTo(a.lastEaten);
      });
  return result.take(limit).toList(growable: false);
}

/// Copie de [meal] vers [date] et [type] (LOG-07) : mêmes aliments,
/// quantités et valeurs figées d'origine (décision du 20 décembre 2026),
/// nouveaux identifiants.
Meal copyMeal(
  Meal meal, {
  required String mealId,
  required DateTime date,
  required MealType type,
  required String Function() newItemId,
  required DateTime now,
}) {
  if (meal.items.isEmpty) throw ArgumentError('Repas vide : ${meal.id}.');
  return Meal(
    id: mealId,
    userId: meal.userId,
    date: civilDay(date),
    type: type,
    recipeId: meal.recipeId,
    name: meal.name,
    items: [
      for (final item in meal.items)
        MealItem(
          id: newItemId(),
          foodId: item.foodId,
          foodName: item.foodName,
          nutritionBasis: item.nutritionBasis,
          macrosPer100: item.macrosPer100,
          quantity: item.quantity,
          unit: item.unit,
          servingSize: item.servingSize,
          secondaryPer100: item.secondaryPer100,
        ),
    ],
    createdAt: now,
    updatedAt: now,
  );
}

/// Résultats de recherche avec les favoris en tête (FOOD-04), ordre
/// d'origine conservé à l'intérieur de chaque groupe.
List<Food> favoritesFirst(List<Food> foods, Set<String> favoriteIds) => [
  for (final f in foods)
    if (favoriteIds.contains(f.id)) f,
  for (final f in foods)
    if (!favoriteIds.contains(f.id)) f,
];
