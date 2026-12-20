import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20);
  late MakrosDatabase db;
  late ShoppingAlternativesService service;
  var n = 0;

  Food food(String id, String name, double p, double c, double f) => Food(
    id: id,
    name: name,
    macros: Macros(
      calories: 4 * p + 4 * c + 9 * f,
      protein: p,
      carbohydrates: c,
      fat: f,
    ),
  );
  final chicken = food('poulet', 'Blanc de poulet', 31, 0, 3.6);
  final turkey = food('dinde', 'Escalope de dinde', 29, 0, 2);
  final rice = food('riz', 'Riz basmati', 7, 78, 0.6);
  final chickenThigh = food('cuisse', 'Cuisse de poulet', 24, 0, 10);

  MealItem item(Food f, double q) => MealItem(
    id: 'it${n++}',
    foodId: f.id,
    foodName: f.name,
    macrosPer100: f.macros,
    quantity: q,
  );

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    service = ShoppingAlternativesService(
      shopping: ShoppingRepository(db, clock: () => today),
      plans: PlannedMealRepository(db, clock: () => today),
      recipes: RecipeRepository(db, clock: () => today),
      foods: FoodRepository(db, clock: () => today),
      favorites: FavoriteRepository(db, clock: () => today),
      pantry: PantryRepository(db, clock: () => today),
      meals: MealRepository(db, clock: () => today),
      newId: () => 'n${n++}',
      clock: () => today,
    );
    for (final f in [chicken, rice, chickenThigh]) {
      await FoodRepository(db).saveFood(f, userId: user);
    }
    await FavoriteRepository(
      db,
    ).addFood(FavoriteFood.fromFood(userId: user, food: turkey, now: today));
    await PlannedMealRepository(db).savePlan(
      PlannedMeal(
        id: 'p1',
        userId: user,
        date: today.add(const Duration(days: 1)),
        type: MealType.lunch,
        items: [item(chicken, 150), item(rice, 80)],
        createdAt: today,
        updatedAt: today,
      ),
    );
    await ShoppingRepository(db).saveList(
      ShoppingList(
        id: 'l1',
        userId: user,
        name: 'Semaine',
        fromDate: today,
        toDate: today.add(const Duration(days: 6)),
        items: [
          ShoppingItem(
            id: 's1',
            shoppingListId: 'l1',
            foodId: chicken.id,
            name: chicken.name,
            macrosPer100: chicken.macros,
            quantity: 150,
            unit: QuantityUnit.gram,
            status: ShoppingItemStatus.unavailable,
            createdAt: today,
            updatedAt: today,
          ),
        ],
        createdAt: today,
        updatedAt: today,
      ),
    );
  });
  tearDown(() => db.close());

  test('alternatives locales : favori et aliment au nom proche', () async {
    final alts = await service.alternatives(user, 'l1', 's1', today: today);
    expect(alts.local.map((a) => a.food.id), ['dinde', 'cuisse']);
  });

  test('remplacement : liste et repas prévus de la période', () async {
    final r = await service.replace(user, 'l1', 's1', turkey);
    expect(r.item.foodId, 'dinde');
    expect(r.item.quantity, 165); // 150 × 31 / 29 = 160,3 → 165
    expect(r.changedPlans.map((p) => p.id), ['p1']);
    expect(r.caloriesDeltaKcal, closeTo(-20.2, 0.1));
    final list = await ShoppingRepository(db).list(user, 'l1');
    expect(list!.items.single.foodId, 'dinde');
    expect(list.items.single.status, ShoppingItemStatus.toBuy);
    final plan = (await PlannedMealRepository(
      db,
    ).plansOn(user, today.add(const Duration(days: 1)))).single;
    expect(plan.items.map((i) => i.foodId), ['dinde', 'riz']);
    expect(plan.items.first.quantity, 160);

    // Un remplaçant d'un autre rôle est refusé.
    await expectLater(
      service.replace(user, 'l1', 's1', rice),
      throwsArgumentError,
    );
  });
}
