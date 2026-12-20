import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2026, 12, 20, 10);
  final monday = DateTime.utc(2026, 12, 21);
  const rice = Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3);
  late MakrosDatabase db;
  late ShoppingService service;
  var n = 0;

  MealItem riceItem(double qty) => MealItem(
    id: 'mi-${n++}',
    foodId: 'rice',
    foodName: 'Riz',
    macrosPer100: rice,
    quantity: qty,
  );

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    service = ShoppingService(
      shopping: ShoppingRepository(db, clock: () => now),
      plans: PlannedMealRepository(db, clock: () => now),
      recipes: RecipeRepository(db, clock: () => now),
      pantry: PantryRepository(db, clock: () => now),
      newId: () => 'id-${n++}',
      clock: () => now,
    );
  });
  tearDown(() => db.close());

  test('génère, achète, range : le garde-manger se remplit', () async {
    for (final (i, qty) in [(0, 120.0), (2, 150.0), (9, 500.0)]) {
      await PlannedMealRepository(db).savePlan(
        PlannedMeal(
          id: 'p$i',
          userId: user,
          date: monday.add(Duration(days: i)),
          type: MealType.lunch,
          items: [riceItem(qty)],
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await PantryRepository(db).setItem(
      PantryItem(
        userId: user,
        foodId: 'rice',
        foodName: 'Riz',
        macrosPer100: rice,
        availableQuantity: 100,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final generated = await service.generate(
      userId: user,
      from: monday,
      to: monday.add(const Duration(days: 6)),
      name: 'Semaine 52',
    );
    // 120 + 150 (le plan du 30 est hors période) − 100 en stock.
    final item = generated.list.items.single;
    expect(item.quantity, 170);

    final repo = ShoppingRepository(db);
    await repo.setStatus(item.id, ShoppingItemStatus.purchased);
    final report = await service.putAway(user, generated.list.id);
    expect(report.pantry.single.availableQuantity, 270);
    expect(
      (await PantryRepository(db).item(user, 'rice'))!.availableQuantity,
      270,
    );

    // Une seconde fois : rien de plus.
    final again = await service.putAway(user, generated.list.id);
    expect(again.pantry, isEmpty);
    expect(
      (await PantryRepository(db).item(user, 'rice'))!.availableQuantity,
      270,
    );
  });
}
