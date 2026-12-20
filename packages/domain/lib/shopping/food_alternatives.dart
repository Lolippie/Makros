import 'dart:math';

import 'package:makros_models/models.dart';

/// Alternatives à un article de courses (SHOP-06, décisions du
/// 20 décembre 2026) : même rôle (macro principale), valeurs pour 100 g
/// proches, même catégorie en priorité.

/// Écart maximal des macros pour 100 (en kcal) entre un aliment et son
/// remplaçant.
const maxAlternativeDistanceKcal = 150.0;

/// Macro qui apporte le plus de calories à un aliment.
enum MacroRole { protein, carbohydrates, fat }

MacroRole? macroRoleOf(Macros per100) {
  final shares = {
    MacroRole.protein: per100.protein * 4,
    MacroRole.carbohydrates: per100.carbohydrates * 4,
    MacroRole.fat: per100.fat * 9,
  };
  final best = shares.entries.reduce((a, b) => b.value > a.value ? b : a);
  return best.value > 0 ? best.key : null;
}

double _grams(Macros m, MacroRole role) => switch (role) {
  MacroRole.protein => m.protein,
  MacroRole.carbohydrates => m.carbohydrates,
  MacroRole.fat => m.fat,
};

class FoodAlternative {
  const FoodAlternative({
    required this.food,
    required this.distance,
    required this.sameCategory,
  });

  final Food food;

  /// Écart des macros pour 100 (en kcal) : plus petit = plus proche.
  final double distance;
  final bool sameCategory;
}

/// Candidats de même base (100 g ou 100 ml) et de même rôle que
/// [macrosPer100], triés : même catégorie d'abord, puis macros proches.
List<FoodAlternative> foodAlternatives({
  required String originalFoodId,
  required Macros macrosPer100,
  required NutritionBasis nutritionBasis,
  FoodCategory? category,
  required Iterable<Food> candidates,
  int limit = 10,
}) {
  final role = macroRoleOf(macrosPer100);
  if (role == null) return const [];
  final seen = <String>{originalFoodId};
  final result = <FoodAlternative>[];
  for (final food in candidates) {
    if (!seen.add(food.id)) continue;
    if (food.nutritionBasis != nutritionBasis) continue;
    if (macroRoleOf(food.macros) != role) continue;
    final dp = 4 * (food.macros.protein - macrosPer100.protein);
    final dc = 4 * (food.macros.carbohydrates - macrosPer100.carbohydrates);
    final df = 9 * (food.macros.fat - macrosPer100.fat);
    final distance = sqrt(dp * dp + dc * dc + df * df);
    // Garde-fous (décision du 20 décembre 2026) : catégorie différente
    // exclue quand les deux sont connues ; écart trop grand exclu (un saumon
    // et une huile ont le même rôle « lipides »).
    if (category != null &&
        food.foodCategory != null &&
        food.foodCategory != category) {
      continue;
    }
    if (distance > maxAlternativeDistanceKcal) continue;
    result.add(
      FoodAlternative(
        food: food,
        distance: distance,
        sameCategory: category != null && food.foodCategory == category,
      ),
    );
  }
  result.sort((a, b) {
    if (a.sameCategory != b.sameCategory) return a.sameCategory ? -1 : 1;
    return a.distance.compareTo(b.distance);
  });
  return result.take(limit).toList(growable: false);
}

/// Quantité de base (g ou ml) ; null pour des portions de taille inconnue.
double? baseAmount(double quantity, QuantityUnit unit, double? servingSize) =>
    switch (unit) {
      QuantityUnit.serving =>
        servingSize == null ? null : quantity * servingSize,
      _ => quantity,
    };

/// Quantité de [to] qui apporte autant de la macro principale de [from]
/// que [amount] de [from] ; null si [to] n'en contient pas.
double? equivalentAmount({
  required Macros from,
  required Macros to,
  required double amount,
}) {
  final role = macroRoleOf(from);
  if (role == null) return null;
  final target = _grams(to, role);
  if (target <= 0) return null;
  return amount * _grams(from, role) / target;
}

/// Article remplacé par [replacement] : quantité équivalente arrondie au-
/// dessus à 5 g ou 5 ml (inconnue si la quantité d'origine l'est), statut
/// « à acheter ». Seul un article à acheter ou indisponible se remplace.
ShoppingItem replaceShoppingItem(
  ShoppingItem item,
  Food replacement, {
  required DateTime now,
}) {
  final from = item.macrosPer100;
  if (from == null) throw ArgumentError('Article libre : rien à comparer.');
  if (item.status != ShoppingItemStatus.toBuy &&
      item.status != ShoppingItemStatus.unavailable) {
    throw StateError('Article déjà acheté ou annulé.');
  }
  if (replacement.nutritionBasis != item.nutritionBasis) {
    throw ArgumentError('Remplaçant en ml pour un article en g, ou inverse.');
  }
  if (macroRoleOf(replacement.macros) != macroRoleOf(from)) {
    throw ArgumentError('Remplaçant d’un autre rôle (macro principale).');
  }
  final q = item.quantity;
  final base = q == null || item.unit == null
      ? null
      : baseAmount(q, item.unit!, item.servingSize);
  final amount = base == null
      ? null
      : equivalentAmount(from: from, to: replacement.macros, amount: base);
  return ShoppingItem(
    id: item.id,
    shoppingListId: item.shoppingListId,
    foodId: replacement.id,
    name: replacement.name,
    nutritionBasis: replacement.nutritionBasis,
    macrosPer100: replacement.macros,
    servingSize: replacement.servingSize,
    quantity: amount == null ? null : (amount / 5).ceil() * 5.0,
    unit: amount == null ? null : replacement.nutritionBasis.unit,
    store: item.store,
    createdAt: item.createdAt,
    updatedAt: now,
  );
}

class PlannedMealReplacement {
  const PlannedMealReplacement({
    required this.changed,
    required this.unconverted,
    this.caloriesDeltaKcal = 0,
  });

  /// Repas prévus modifiés, à enregistrer.
  final List<PlannedMeal> changed;

  /// Repas où l'aliment garde sa place : portions de taille inconnue.
  final List<PlannedMeal> unconverted;

  /// Écart de calories des repas modifiés (remplaçant − original) : la
  /// macro principale est conservée, pas forcément les calories.
  final double caloriesDeltaKcal;
}

/// Remplace [originalFoodId] par [replacement] dans les aliments libres des
/// repas prévus non mangés ; quantité équivalente arrondie au gramme.
/// Les recettes ne sont pas modifiées.
PlannedMealReplacement replaceInPlannedMeals(
  List<PlannedMeal> plans, {
  required String originalFoodId,
  required Food replacement,
  required String Function() newId,
  required DateTime now,
}) {
  final changed = <PlannedMeal>[];
  var delta = 0.0;
  final unconverted = <PlannedMeal>[];
  for (final plan in plans) {
    if (plan.isEaten || !plan.items.any((i) => i.foodId == originalFoodId)) {
      continue;
    }
    var skipped = false;
    final items = <MealItem>[];
    for (final item in plan.items) {
      final base = item.foodId == originalFoodId
          ? baseAmount(item.quantity, item.unit, item.servingSize)
          : null;
      final amount = base == null
          ? null
          : equivalentAmount(
              from: item.macrosPer100,
              to: replacement.macros,
              amount: base,
            );
      if (item.foodId != originalFoodId ||
          amount == null ||
          replacement.nutritionBasis != item.nutritionBasis) {
        if (item.foodId == originalFoodId) skipped = true;
        items.add(item);
        continue;
      }
      final swapped = MealItem(
        id: newId(),
        foodId: replacement.id,
        foodName: replacement.name,
        nutritionBasis: replacement.nutritionBasis,
        macrosPer100: replacement.macros,
        quantity: max(1, amount.roundToDouble()),
        unit: replacement.nutritionBasis.unit,
        servingSize: replacement.servingSize,
        secondaryPer100: replacement.secondaryNutrients,
      );
      delta += swapped.macros.calories - item.macros.calories;
      items.add(swapped);
    }
    if (skipped) unconverted.add(plan);
    if (items.any((i) => i.foodId == replacement.id)) {
      changed.add(
        PlannedMeal(
          id: plan.id,
          userId: plan.userId,
          date: plan.date,
          type: plan.type,
          name: plan.name,
          recipeId: plan.recipeId,
          recipeServings: plan.recipeServings,
          items: items,
          createdAt: plan.createdAt,
          updatedAt: now,
        ),
      );
    }
  }
  return PlannedMealReplacement(
    changed: changed,
    unconverted: unconverted,
    caloriesDeltaKcal: delta,
  );
}
