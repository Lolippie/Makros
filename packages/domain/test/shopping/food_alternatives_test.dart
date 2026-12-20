import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20);
  Food food(
    String id,
    double p,
    double c,
    double f, {
    FoodCategory? category,
    NutritionBasis basis = NutritionBasis.per100g,
  }) => Food(
    id: id,
    name: id,
    macros: Macros(
      calories: 4 * p + 4 * c + 9 * f,
      protein: p,
      carbohydrates: c,
      fat: f,
    ),
    nutritionBasis: basis,
    foodCategory: category,
  );

  final chicken = food('poulet', 31, 0, 3.6, category: FoodCategory.meat);
  final turkey = food('dinde', 29, 0, 2);
  final beef = food('boeuf', 26, 0, 8, category: FoodCategory.meat);
  final salmon = food('saumon', 20, 0, 13);
  final rice = food('riz', 7, 78, 0.6);
  final shake = food('boisson', 30, 3, 1, basis: NutritionBasis.per100ml);

  test('écart trop grand ou autre catégorie : exclus', () {
    final oil = food('huile', 0, 0, 100);
    final fish = food('maquereau', 19, 0, 14, category: FoodCategory.fish);
    final salmonFish = food('saumon2', 20, 0, 13, category: FoodCategory.fish);
    final alts = foodAlternatives(
      originalFoodId: salmonFish.id,
      macrosPer100: salmonFish.macros,
      nutritionBasis: NutritionBasis.per100g,
      category: FoodCategory.fish,
      candidates: [
        oil,
        fish,
        food('lardons', 15, 0, 20, category: FoodCategory.meat),
      ],
    );
    expect(alts.map((a) => a.food.id), ['maquereau']);
  });

  test('rôle : macro qui apporte le plus de calories', () {
    expect(macroRoleOf(chicken.macros), MacroRole.protein);
    expect(macroRoleOf(salmon.macros), MacroRole.fat);
    expect(macroRoleOf(rice.macros), MacroRole.carbohydrates);
  });

  test('même rôle et même base ; même catégorie, puis macros proches', () {
    final alts = foodAlternatives(
      originalFoodId: chicken.id,
      macrosPer100: chicken.macros,
      nutritionBasis: chicken.nutritionBasis,
      category: chicken.foodCategory,
      candidates: [chicken, rice, salmon, shake, turkey, beef, turkey],
    );
    expect(alts.map((a) => a.food.id), ['boeuf', 'dinde']);
    expect(alts.first.sameCategory, isTrue);
  });

  test('article remplacé : protéines équivalentes, arrondi à 5 g', () {
    final item = ShoppingItem(
      id: 'i1',
      shoppingListId: 'l1',
      foodId: chicken.id,
      name: chicken.name,
      macrosPer100: chicken.macros,
      quantity: 200,
      unit: QuantityUnit.gram,
      store: 'Marché',
      status: ShoppingItemStatus.unavailable,
      createdAt: now,
      updatedAt: now,
    );
    final r = replaceShoppingItem(item, turkey, now: now);
    expect(r.foodId, 'dinde');
    expect(r.quantity, 215); // 200 × 31 / 29 = 213,8
    expect(r.status, ShoppingItemStatus.toBuy);
    expect(r.store, 'Marché');
    expect(
      () => replaceShoppingItem(item, shake, now: now),
      throwsArgumentError,
    );
  });

  test('repas prévus : aliments libres remplacés, mangés ignorés', () {
    var n = 0;
    MealItem item(Food f, double q, {QuantityUnit unit = QuantityUnit.gram}) =>
        MealItem(
          id: 'it${n++}',
          foodId: f.id,
          foodName: f.name,
          macrosPer100: f.macros,
          quantity: q,
          unit: unit,
        );
    PlannedMeal plan(String id, List<MealItem> items, {String? eaten}) =>
        PlannedMeal(
          id: id,
          userId: 'u1',
          date: now,
          type: MealType.lunch,
          items: items,
          eatenMealId: eaten,
          createdAt: now,
          updatedAt: now,
        );
    final result = replaceInPlannedMeals(
      [
        plan('p1', [item(chicken, 150), item(rice, 80)]),
        plan('p2', [item(chicken, 150)], eaten: 'm1'),
        plan('p3', [item(rice, 80)]),
      ],
      originalFoodId: chicken.id,
      replacement: turkey,
      newId: () => 'new${n++}',
      now: now,
    );
    expect(result.changed.map((p) => p.id), ['p1']);
    final items = result.changed.single.items;
    expect(items.first.foodId, 'dinde');
    expect(items.first.quantity, 160); // 150 × 31 / 29 = 160,3
    expect(items.last.foodId, 'riz');
    expect(result.unconverted, isEmpty);
    // 160 g de dinde (≈ 214 kcal) au lieu de 150 g de poulet (≈ 235 kcal).
    expect(result.caloriesDeltaKcal, closeTo(-20.2, 0.1));
  });
}
