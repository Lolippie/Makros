import 'package:makros_models/models.dart';

/// Aliments à acheter pour une portion de [recipe] : absents du
/// garde-manger, ou en quantité connue insuffisante. Un aliment en stock sans
/// quantité est supposé suffisant.
List<String> missingFor(Recipe recipe, List<PantryItem> pantry) {
  final stock = {for (final p in pantry) p.foodId: p};
  final needed = <String, double>{};
  final names = <String, String>{};
  for (final i in recipe.ingredients) {
    names[i.foodId] = i.foodName;
    final quantity = i.hasCompatibleUnit ? i.baseQuantity / recipe.servings : 0;
    needed[i.foodId] = (needed[i.foodId] ?? 0) + quantity;
  }
  return [
    for (final MapEntry(key: id, value: quantity) in needed.entries)
      if (!stock.containsKey(id) ||
          (stock[id]!.availableBaseQuantity ?? double.infinity) <
              quantity - .001)
        names[id]!,
  ];
}

String availabilityText(List<String> missing) => switch (missing.length) {
  0 => 'Tu as tout',
  1 || 2 => 'Il manque : ${missing.join(' et ').toLowerCase()}',
  final n => 'Il manque : $n aliments',
};

typedef CookableRecipe = ({Recipe recipe, List<String> missing});

/// Plats faisables avec [pantry], à un aliment près ; complets d'abord.
List<CookableRecipe> cookableRecipes(
  List<Recipe> recipes,
  List<PantryItem> pantry,
) {
  final found = <CookableRecipe>[
    for (final r in recipes)
      if (r.ingredients.isNotEmpty && r.servings > 0)
        (recipe: r, missing: missingFor(r, pantry)),
  ];
  return [
    for (final count in [0, 1])
      for (final c in found)
        // Rien en stock : ce n'est pas « à un aliment près ».
        if (c.missing.length == count &&
            (count == 0 || c.recipe.ingredients.length > 1))
          c,
  ];
}
