import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2027, 1, 2, 10);
  final today = DateTime.utc(2027, 1, 2);
  Food rice(double kcal) => Food(
    id: 'rice',
    name: 'Riz',
    macros: Macros(calories: kcal, protein: 3, carbohydrates: 28, fat: 0),
  );
  late MakrosDatabase db;
  late FoodEditService service;
  MealItem item(String id) =>
      MealItem.fromFood(id: id, food: rice(130), quantity: 200);
  double kcal(Iterable<MealItem> items) => items.single.macrosPer100.calories;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    service = FoodEditService(
      foods: FoodRepository(db),
      favorites: FavoriteRepository(db),
      recipes: RecipeRepository(db),
      plans: PlannedMealRepository(db),
      pantry: PantryRepository(db),
    );
  });
  tearDown(() => db.close());

  PlannedMeal plan(String id, DateTime date) => PlannedMeal(
    id: id,
    userId: user,
    date: date,
    type: MealType.lunch,
    items: [item('i-$id')],
    createdAt: now,
    updatedAt: now,
  );

  test('la correction suit partout sauf dans les repas mangés', () async {
    final meals = MealRepository(db);
    await service.foods.saveFood(rice(130), userId: user);
    await service.favorites.addFood(
      FavoriteFood.fromFood(userId: user, food: rice(130), now: now),
    );
    await service.pantry.setItem(
      PantryItem.fromFood(
        userId: user,
        food: rice(130),
        availableQuantity: 500,
        now: now,
      ),
    );
    await service.recipes.saveRecipe(
      Recipe(
        id: 'r',
        userId: user,
        name: 'Plat',
        ingredients: [item('ri')],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await service.plans.savePlan(plan('futur', today));
    await service.plans.savePlan(
      plan('passe', today.subtract(const Duration(days: 1))),
    );
    await meals.saveMeal(
      Meal(
        id: 'm',
        userId: user,
        date: today,
        type: MealType.lunch,
        items: [item('mi')],
        createdAt: now,
        updatedAt: now,
      ),
    );

    Future<List<double>> values() async => [
      (await service.foods.foods(user)).single.macros.calories,
      (await service.favorites.foods(user)).single.macrosPer100.calories,
      (await service.pantry.item(user, 'rice'))!.macrosPer100.calories,
      kcal((await service.recipes.recipe('r'))!.ingredients),
      kcal((await service.plans.plansOn(user, today)).single.items),
    ];
    final undo = await service.update(
      user,
      previous: rice(130),
      food: rice(150),
      today: today,
    );
    expect(await values(), everyElement(150));
    expect((await service.pantry.item(user, 'rice'))!.availableQuantity, 500);
    expect(kcal((await meals.mealsOn(user, today)).single.items), 130);
    final past = await service.plans.plansOn(
      user,
      today.subtract(const Duration(days: 1)),
    );
    expect(kcal(past.single.items), 130);

    await undo();
    expect(await values(), everyElement(130));
  });

  test('une fiche Open Food Facts reste dans le cache du téléphone', () async {
    await service.foods.saveFood(rice(130), source: FoodSource.openFoodFacts);
    await service.update(
      user,
      previous: rice(130),
      food: rice(150),
      today: today,
    );
    final row = await db.select(db.foods).getSingle();
    expect(row.userId, isNull);
    expect(row.source, 'openFoodFacts');
    expect(row.calories, 150);
  });
}
