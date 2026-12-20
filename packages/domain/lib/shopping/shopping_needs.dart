import 'package:makros_models/models.dart';

/// Besoin en un aliment pour une période de repas prévus.
class ShoppingNeed {
  const ShoppingNeed({
    required this.foodId,
    required this.foodName,
    required this.nutritionBasis,
    required this.macrosPer100,
    required this.servingSize,
    required this.unit,
    required this.needed,
    required this.available,
    required this.inPantry,
  });

  final String foodId;
  final String foodName;
  final NutritionBasis nutritionBasis;
  final Macros macrosPer100;
  final double? servingSize;

  /// g ou ml ; portions seulement si leur taille est inconnue.
  final QuantityUnit unit;

  /// Total des repas prévus, dans [unit].
  final double needed;

  /// Stock du garde-manger comparable, dans [unit] ; null si l'aliment y est
  /// sans quantité connue (considéré comme suffisant).
  final double? available;
  final bool inPantry;

  /// Considéré comme en stock faute de quantité : à vérifier soi-même.
  bool get assumedCovered => inPantry && available == null;

  /// Quantité à acheter, arrondie au-dessus (5 g / 5 ml, portion entière).
  double get toBuy {
    final have = available;
    if (inPantry && have == null) return 0;
    final missing = needed - (have ?? 0);
    if (missing <= 1e-9) return 0;
    final step = unit == QuantityUnit.serving ? 1.0 : 5.0;
    return (missing / step - 1e-9).ceilToDouble() * step;
  }
}

class ShoppingNeeds {
  const ShoppingNeeds({required this.needs, required this.unresolvedPlanIds});

  /// Par nom d'aliment.
  final List<ShoppingNeed> needs;

  /// Repas prévus dont la recette est introuvable : hors du calcul.
  final List<String> unresolvedPlanIds;

  List<ShoppingNeed> get toBuy => [
    for (final n in needs)
      if (n.toBuy > 0) n,
  ];
}

/// Besoins des repas prévus non mangés de [plans] (recettes mises à
/// l'échelle des portions + aliments libres), moins le garde-manger.
///
/// Décisions du 20 décembre 2026 : regroupement par aliment en g ou ml
/// (portions converties si leur taille est connue, sinon ligne en portions
/// à part) ; aucune conversion g ↔ ml ; aliment en stock sans quantité :
/// considéré comme suffisant et signalé ([ShoppingNeed.assumedCovered]).
ShoppingNeeds shoppingNeeds({
  required List<PlannedMeal> plans,
  required Map<String, Recipe> recipes,
  required List<PantryItem> pantry,
}) {
  final totals = <(String, QuantityUnit), _Total>{};
  final unresolved = <String>[];

  void add(MealItem item, double scale) {
    final (unit, quantity) = item.hasCompatibleUnit
        ? (
            item.unit == QuantityUnit.serving
                ? item.nutritionBasis.unit
                : item.unit,
            item.baseQuantity * scale,
          )
        : (item.unit, item.quantity * scale);
    (totals[(item.foodId, unit)] ??= _Total(item, unit)).quantity += quantity;
  }

  for (final plan in plans) {
    if (plan.isEaten) continue;
    final recipeId = plan.recipeId;
    if (recipeId != null) {
      final recipe = recipes[recipeId];
      if (recipe == null || recipe.servings <= 0) {
        unresolved.add(plan.id);
        continue;
      }
      final factor = plan.recipeServings! / recipe.servings;
      for (final ingredient in recipe.ingredients) {
        add(ingredient, factor);
      }
    }
    for (final item in plan.items) {
      add(item, 1);
    }
  }

  final stock = {for (final p in pantry) p.foodId: p};
  final needs =
      [
        for (final t in totals.values)
          ShoppingNeed(
            foodId: t.source.foodId,
            foodName: t.source.foodName,
            nutritionBasis: t.source.nutritionBasis,
            macrosPer100: t.source.macrosPer100,
            servingSize: t.source.servingSize,
            unit: t.unit,
            needed: t.quantity,
            inPantry: stock.containsKey(t.source.foodId),
            available: _available(stock[t.source.foodId], t.unit),
          ),
      ]..sort(
        (a, b) => a.foodName.toLowerCase().compareTo(b.foodName.toLowerCase()),
      );
  return ShoppingNeeds(needs: needs, unresolvedPlanIds: unresolved);
}

/// Liste prête à enregistrer avec les besoins à acheter.
ShoppingList shoppingListFromNeeds({
  required String id,
  required String userId,
  required String name,
  required DateTime fromDate,
  required DateTime toDate,
  required ShoppingNeeds needs,
  required String Function() newId,
  required DateTime now,
}) => ShoppingList(
  id: id,
  userId: userId,
  name: name,
  fromDate: fromDate,
  toDate: toDate,
  items: [
    for (final n in needs.toBuy)
      ShoppingItem(
        id: newId(),
        shoppingListId: id,
        foodId: n.foodId,
        name: n.foodName,
        nutritionBasis: n.nutritionBasis,
        macrosPer100: n.macrosPer100,
        servingSize: n.servingSize,
        quantity: n.toBuy,
        unit: n.unit,
        createdAt: now,
        updatedAt: now,
      ),
  ],
  createdAt: now,
  updatedAt: now,
);

/// « Ranger les courses » : articles achetés, reliés à un aliment et pas
/// encore rangés, ajoutés au garde-manger. Renvoie les articles du
/// garde-manger à enregistrer (créés ou mis à jour).
///
/// Une quantité inconnue (achat ou stock) rend le stock inconnu : on ne
/// l'invente pas.
List<PantryItem> putAwayPurchases({
  required String userId,
  required List<ShoppingItem> items,
  required List<PantryItem> pantry,
  required DateTime now,
}) {
  final result = {for (final p in pantry) p.foodId: p};
  final changed = <String>{};
  for (final item in items) {
    if (!item.readyForPantry) continue;
    final foodId = item.foodId!;
    final existing = result[foodId];
    if (existing == null) {
      result[foodId] = PantryItem(
        userId: userId,
        foodId: foodId,
        foodName: item.name,
        nutritionBasis: item.nutritionBasis,
        macrosPer100: item.macrosPer100!,
        servingSize: item.servingSize,
        unit: item.unit,
        availableQuantity: item.quantity,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      final have = existing.availableQuantity;
      final bought = _convert(
        item.quantity,
        from: item.unit,
        to: existing.unit,
        servingSize: existing.servingSize ?? item.servingSize,
      );
      result[foodId] = PantryItem(
        userId: existing.userId,
        foodId: existing.foodId,
        foodName: existing.foodName,
        nutritionBasis: existing.nutritionBasis,
        macrosPer100: existing.macrosPer100,
        servingSize: existing.servingSize,
        unit: existing.unit,
        availableQuantity: have == null || bought == null
            ? null
            : have + bought,
        createdAt: existing.createdAt,
        updatedAt: now,
      );
    }
    changed.add(foodId);
  }
  return [for (final id in changed) result[id]!];
}

class _Total {
  _Total(this.source, this.unit);

  final MealItem source;
  final QuantityUnit unit;
  double quantity = 0;
}

double? _available(PantryItem? item, QuantityUnit unit) {
  if (item == null) return 0;
  final have = item.availableQuantity;
  if (have == null) return null;
  return _convert(
        have,
        from: item.unit,
        to: unit,
        servingSize: item.servingSize,
      ) ??
      0;
}

/// Conversion portions ↔ g/ml (jamais g ↔ ml).
double? _convert(
  double? quantity, {
  required QuantityUnit? from,
  required QuantityUnit to,
  required double? servingSize,
}) {
  if (quantity == null || from == null) return null;
  if (from == to) return quantity;
  final size = servingSize;
  if (size == null || size <= 0) return null;
  if (from == QuantityUnit.serving) {
    return to == QuantityUnit.serving ? quantity : quantity * size;
  }
  if (to == QuantityUnit.serving) return quantity / size;
  return null; // g ↔ ml
}
