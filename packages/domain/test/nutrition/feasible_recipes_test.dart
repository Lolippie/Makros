import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);

  const chicken = Food(
    id: 'chicken',
    name: 'Poulet',
    macros: Macros(calories: 165, protein: 31, carbohydrates: 0, fat: 3.6),
  );
  const rice = Food(
    id: 'rice',
    name: 'Riz cuit',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const pasta = Food(
    id: 'pasta',
    name: 'Pâtes',
    macros: Macros(calories: 350, protein: 12, carbohydrates: 70, fat: 2),
  );
  const cream = Food(
    id: 'cream',
    name: 'Crème',
    macros: Macros(calories: 300, protein: 2, carbohydrates: 3, fat: 30),
  );
  const egg = Food(
    id: 'egg',
    name: 'Œuf',
    servingSize: 50,
    macros: Macros(calories: 143, protein: 12.6, carbohydrates: 0.7, fat: 9.5),
  );

  Recipe recipe(
    String id,
    String name,
    List<(Food, double)> items, {
    int servings = 1,
  }) => Recipe(
    id: id,
    userId: 'u1',
    name: name,
    servings: servings,
    ingredients: [
      for (final (food, grams) in items)
        MealItem.fromFood(id: '$id-${food.id}', food: food, quantity: grams),
    ],
    createdAt: at,
    updatedAt: at,
  );

  PantryItem stock(Food food, {double? available, QuantityUnit? unit}) =>
      PantryItem.fromFood(
        userId: 'u1',
        food: food,
        unit: unit,
        availableQuantity: available,
        now: at,
      );

  // Une portion : 150 g de poulet + 200 g de riz = 507,5 kcal, 51,9 g P.
  final chickenRice = recipe('cr', 'Poulet riz', [
    (chicken, 300),
    (rice, 400),
  ], servings: 2);
  // Une portion : 120 g de pâtes + 50 g de crème = 570 kcal, 15,4 g P.
  final carbonara = recipe('carbo', 'Pâtes crème', [(pasta, 120), (cream, 50)]);
  final omelette = recipe('omelette', 'Omelette', [(egg, 150)]);

  const lunch = Macros(calories: 760, protein: 78, carbohydrates: 84, fat: 10);

  test('recette complète : portions ajustées à la cible', () {
    final result = feasibleRecipes(
      recipes: [chickenRice],
      pantry: [stock(chicken), stock(rice)],
      target: lunch,
    ).single;
    expect(result.isComplete, isTrue);
    expect(result.servings, 1.5); // 1,5 × 51,9 g ≈ 78 g de protéines
    expect(result.result.status, SolverStatus.onTarget);
  });

  test('à un ingrédient près : manquant listé, au-delà ignorée', () {
    final results = feasibleRecipes(
      recipes: [chickenRice, carbonara],
      pantry: [stock(chicken)],
      target: lunch,
    );
    expect([for (final r in results) r.recipe.id], ['cr']);
    expect(results.single.missing.single.foodId, 'rice');

    final strict = feasibleRecipes(
      recipes: [chickenRice],
      pantry: [stock(chicken)],
      target: lunch,
      config: const FeasibleRecipesConfig(maxMissing: 0),
    );
    expect(strict, isEmpty);
  });

  test('stock connu : portions plafonnées, conversion portion → g', () {
    // 3 œufs disponibles = 150 g = une omelette.
    final result = feasibleRecipes(
      recipes: [omelette],
      pantry: [stock(egg, available: 3, unit: QuantityUnit.serving)],
      target: lunch,
    ).single;
    expect(result.maxServings, 1);
    expect(result.servings, lessThanOrEqualTo(1));

    // 100 g de poulet pour 150 g par portion : demi-portion au plus.
    final limited = feasibleRecipes(
      recipes: [chickenRice],
      pantry: [stock(chicken, available: 100), stock(rice)],
      target: lunch,
    ).single;
    expect(limited.maxServings, closeTo(2 / 3, 1e-9));
    expect(limited.servings, 0.5);
    expect(limited.result.status, SolverStatus.approximate);

    // Moins d'une demi-portion possible : recette ignorée.
    expect(
      feasibleRecipes(
        recipes: [chickenRice],
        pantry: [stock(chicken, available: 50), stock(rice)],
        target: lunch,
      ),
      isEmpty,
    );
  });

  test('plafond par défaut de 3 portions', () {
    final result = feasibleRecipes(
      recipes: [omelette],
      pantry: [stock(egg)],
      target: const Macros(
        calories: 5000,
        protein: 300,
        carbohydrates: 10,
        fat: 200,
      ),
    ).single;
    expect(result.servings, 3);
  });

  test('tri : complètes, puis sur la cible, puis plus proches', () {
    final results = feasibleRecipes(
      recipes: [carbonara, omelette, chickenRice],
      pantry: [stock(chicken), stock(rice), stock(pasta), stock(cream)],
      target: lunch,
    );
    expect([for (final r in results) r.recipe.id], ['cr', 'carbo', 'omelette']);
    expect(results.last.isComplete, isFalse);
  });

  test('vers un repas prévu, refusé si rien à combler', () {
    final result = feasibleRecipes(
      recipes: [chickenRice],
      pantry: [stock(chicken), stock(rice)],
      target: lunch,
    ).single;
    final plan = result.toPlannedMeal(
      id: 'p1',
      date: DateTime.utc(2026, 12, 22),
      type: MealType.lunch,
      now: at,
    );
    expect(plan.recipeId, 'cr');
    expect(plan.recipeServings, 1.5);
    expect(
      plannedMealMacros(plan, recipe: chickenRice)!.protein,
      closeTo(result.result.achieved.protein, 1e-9),
    );

    final nothing = feasibleRecipes(
      recipes: [chickenRice],
      pantry: [stock(chicken), stock(rice)],
      target: const Macros(calories: 0, protein: 0, carbohydrates: 0, fat: 0),
    ).single;
    expect(nothing.servings, 0);
    expect(
      () => nothing.toPlannedMeal(
        id: 'p2',
        date: DateTime.utc(2026, 12, 22),
        type: MealType.lunch,
        now: at,
      ),
      throwsStateError,
    );
  });
}
