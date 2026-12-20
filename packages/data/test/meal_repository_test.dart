import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  late MakrosDatabase db;
  late MealRepository repo;
  var clock = DateTime.utc(2026, 12, 2, 12);
  final day = DateTime.utc(2026, 12, 1);

  const rice = Food(
    id: 'rice',
    name: 'Riz',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const yogurt = Food(
    id: 'yogurt',
    name: 'Yaourt',
    macros: Macros(
      calories: 60,
      protein: 4,
      carbohydrates: 5,
      fat: 3,
      fiber: 0,
    ),
    servingSize: 125,
  );

  Meal meal(List<MealItem> items, {String id = 'm1', String user = 'u1'}) =>
      Meal(
        id: id,
        userId: user,
        date: day,
        type: MealType.lunch,
        items: items,
        createdAt: clock,
        updatedAt: clock,
      );

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = MealRepository(db, clock: () => clock);
  });
  tearDown(() => db.close());

  test('aller-retour : copie figée, unité, fibres inconnues', () async {
    await repo.saveMeal(
      meal([
        MealItem.fromFood(id: 'a', food: rice, quantity: 150),
        MealItem.fromFood(
          id: 'b',
          food: yogurt,
          quantity: 1,
          unit: QuantityUnit.serving,
        ),
      ]),
    );
    final meals = await repo.mealsOn('u1', day);
    expect(meals, hasLength(1));
    final items = meals.single.items;
    expect(items.map((i) => i.id), ['a', 'b']);
    expect(items[0].foodName, 'Riz');
    expect(items[0].macrosPer100.fiber, isNull);
    expect(items[1].unit, QuantityUnit.serving);
    expect(items[1].macros.calories, closeTo(75, 1e-9));
    // Une fibre inconnue rend le total du repas inconnu.
    expect(meals.single.totalMacros.fiber, isNull);
  });

  test(
    'ingrédient retiré : suppression logique, version incrémentée',
    () async {
      await repo.saveMeal(
        meal([
          MealItem.fromFood(id: 'a', food: rice, quantity: 100),
          MealItem.fromFood(id: 'b', food: yogurt, quantity: 100),
        ]),
      );
      clock = clock.add(const Duration(minutes: 5));
      await repo.saveMeal(
        meal([MealItem.fromFood(id: 'a', food: rice, quantity: 200)]),
      );

      final items = (await repo.mealsOn('u1', day)).single.items;
      expect(items.map((i) => i.id), ['a']);
      expect(items.single.quantity, 200);

      final rows = await db.select(db.mealItems).get();
      final removed = rows.firstWhere((r) => r.id == 'b');
      expect(removed.deletedAt, clock);
      expect(removed.version, 2);
      expect(rows.firstWhere((r) => r.id == 'a').version, 2);
      expect((await db.select(db.meals).getSingle()).version, 2);
    },
  );

  test('ajouter un repas révoque la validation manuelle du jour', () async {
    await repo.setManualValidation('u1', day, validated: true);
    expect((await repo.manualValidation('u1', day))!.manuallyValidated, true);

    await repo.saveMeal(
      meal([MealItem.fromFood(id: 'a', food: rice, quantity: 100)]),
    );
    expect((await repo.manualValidation('u1', day))!.manuallyValidated, false);
  });

  test('validation manuelle refusée si la journée a des repas', () async {
    await repo.saveMeal(
      meal([MealItem.fromFood(id: 'a', food: rice, quantity: 100)]),
    );
    await expectLater(
      repo.setManualValidation('u1', day, validated: true),
      throwsStateError,
    );
  });

  test('suppression logique du repas et de ses ingrédients', () async {
    await repo.saveMeal(
      meal([MealItem.fromFood(id: 'a', food: rice, quantity: 100)]),
    );
    await repo.deleteMeal('m1');
    expect(await repo.mealsOn('u1', day), isEmpty);
    final row = await db.select(db.meals).getSingle();
    expect(row.deletedAt, isNotNull);
    expect(row.version, 2);
    expect((await db.select(db.mealItems).getSingle()).deletedAt, isNotNull);
    // Après suppression, la journée peut être validée manuellement.
    await repo.setManualValidation('u1', day, validated: true);
  });

  test('isolation : profil et période', () async {
    await repo.saveMeal(
      meal([MealItem.fromFood(id: 'a', food: rice, quantity: 100)]),
    );
    expect(await repo.mealsOn('u2', day), isEmpty);
    expect(
      await repo.mealsBetween(
        'u1',
        day.add(const Duration(days: 1)),
        day.add(const Duration(days: 7)),
      ),
      isEmpty,
    );
    expect(
      await repo.mealsBetween('u1', day.subtract(const Duration(days: 6)), day),
      hasLength(1),
    );
    await expectLater(
      repo.saveMeal(meal(const [], user: 'u2')),
      throwsArgumentError,
    );
  });

  test('ingrédients en double refusés', () async {
    await expectLater(
      repo.saveMeal(
        meal([
          MealItem.fromFood(id: 'a', food: rice, quantity: 100),
          MealItem.fromFood(id: 'a', food: rice, quantity: 50),
        ]),
      ),
      throwsArgumentError,
    );
  });

  test('sucres, graisses saturées et sel figés dans le repas', () async {
    const bread = Food(
      id: 'bread',
      name: 'Pain',
      macros: Macros(calories: 260, protein: 9, carbohydrates: 50, fat: 2),
      secondaryNutrients: SecondaryNutrients(
        sugars: 3,
        saturatedFat: 0.5,
        salt: 1.2,
      ),
    );
    await repo.saveMeal(
      meal([
        MealItem.fromFood(id: 'b', food: bread, quantity: 50),
        MealItem.fromFood(id: 'r', food: rice, quantity: 100),
      ]),
    );
    final items = (await repo.mealsOn('u1', day)).single.items;
    expect(items.first.secondaryPer100!.salt, 1.2);
    expect(items.first.secondaryPer100!.sugars, 3);
    expect(items.first.secondaryPer100!.saturatedFat, 0.5);
    expect(items.last.secondaryPer100, isNull);
  });
}
