import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final day = DateTime(2026, 12, 31, 12);
  var now = DateTime.utc(2026, 12, 31, 10);
  var n = 0;
  late MakrosDatabase db;
  late MealRepository meals;
  late JournalService service;

  MealItem item(String food, double quantity) => MealItem(
    id: 'r-$food',
    foodId: food,
    foodName: food,
    macrosPer100: const Macros(
      calories: 100,
      protein: 10,
      carbohydrates: 10,
      fat: 2,
    ),
    quantity: quantity,
  );
  Recipe recipe({int servings = 1}) => Recipe(
    id: 'recipe',
    userId: user,
    name: 'Poulet riz',
    ingredients: [item('poulet', 200), item('riz', 300)],
    servings: servings,
    createdAt: now,
    updatedAt: now,
  );
  Future<List<JournalEntry>> lunch() async =>
      JournalService.entries(await meals.mealsOn(user, day), MealType.lunch);

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    DateTime tick() => now = now.add(const Duration(seconds: 1));
    meals = MealRepository(db, clock: tick);
    service = JournalService(
      meals: meals,
      newId: () => 'id-${n++}',
      clock: tick,
    );
  });
  tearDown(() => db.close());

  test('ajoute une portion de la recette, annulable', () async {
    final undo = await service.addRecipe(
      recipe(servings: 2),
      date: day,
      type: MealType.lunch,
    );
    final entry = (await lunch()).single;
    expect(entry.isDish, isTrue);
    expect(entry.items.map((i) => i.quantity), [100, 150]);
    expect(entry.meal.date, DateTime.utc(2026, 12, 31));
    await undo();
    expect(await lunch(), isEmpty);
  });

  test('les aliments seuls partagent un repas ; annuler ne retire que '
      'les derniers', () async {
    await service.addFoods(
      user,
      [item('skyr', 200)],
      date: day,
      type: MealType.lunch,
    );
    final undo = await service.addFoods(
      user,
      [item('pomme', 150), item('amandes', 20)],
      date: day,
      type: MealType.lunch,
    );
    expect(await meals.mealsOn(user, day), hasLength(1));
    expect((await lunch()).map((e) => e.name), ['skyr', 'pomme', 'amandes']);
    await undo();
    expect((await lunch()).map((e) => e.name), ['skyr']);
  });

  test('modifier un plat le marque modifié ; annuler le rétablit', () async {
    await service.addRecipe(recipe(), date: day, type: MealType.lunch);
    final entry = (await lunch()).single;
    expect(JournalService.isModified(entry.meal, recipe()), isFalse);
    final undo = await service.update(entry, [
      JournalService.withQuantity(entry.items.first, 250),
      item('huile', 10),
    ]);
    final changed = (await lunch()).single;
    expect(changed.items.map((i) => i.foodName), ['poulet', 'huile']);
    expect(JournalService.isModified(changed.meal, recipe()), isTrue);
    await undo();
    final back = (await lunch()).single;
    expect(back.items.map((i) => i.quantity), [200, 300]);
    expect(JournalService.isModified(back.meal, recipe()), isFalse);
  });

  test('retirer puis annuler remet l’aliment à sa place', () async {
    await service.addFoods(
      user,
      [item('a', 1), item('b', 2), item('c', 3)],
      date: day,
      type: MealType.lunch,
    );
    final undo = await service.remove((await lunch())[1]);
    expect((await lunch()).map((e) => e.name), ['a', 'c']);
    await undo();
    expect((await lunch()).map((e) => e.name), ['a', 'b', 'c']);
  });

  test('retirer le dernier aliment supprime le repas, annulable', () async {
    await service.addFoods(
      user,
      [item('a', 1)],
      date: day,
      type: MealType.lunch,
    );
    final undo = await service.remove((await lunch()).single);
    expect(await meals.mealsOn(user, day), isEmpty);
    await undo();
    expect((await lunch()).single.name, 'a');
  });

  test('changer la quantité d’un aliment garde les autres', () async {
    await service.addFoods(
      user,
      [item('a', 1), item('b', 2)],
      date: day,
      type: MealType.lunch,
    );
    final entry = (await lunch()).first;
    await service.update(entry, [JournalService.withQuantity(entry.item!, 50)]);
    expect((await lunch()).map((e) => e.item!.quantity), [50, 2]);
    expect(
      () =>
          service.update(entry, [JournalService.withQuantity(entry.item!, 0)]),
      throwsArgumentError,
    );
  });
}
