import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2026, 12, 20, 10);
  const rice = Food(
    id: 'rice',
    name: 'Riz basmati',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const brown = Food(
    id: 'brown',
    name: 'Riz complet',
    macros: Macros(calories: 111, protein: 2.6, carbohydrates: 23, fat: 0.9),
  );
  const offOnly = Food(
    id: 'off-1',
    name: 'Riz au lait',
    macros: Macros(calories: 120, protein: 3.5, carbohydrates: 20, fat: 3),
  );
  late MakrosDatabase db;
  late QuickAddService service;
  var n = 0;

  Meal meal(DateTime date, Food food, double qty) => Meal(
    id: 'm-${n++}',
    userId: user,
    date: date,
    type: MealType.lunch,
    items: [MealItem.fromFood(id: 'mi-${n++}', food: food, quantity: qty)],
    createdAt: now,
    updatedAt: now,
  );

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    service = QuickAddService(
      favorites: FavoriteRepository(db, clock: () => now),
      foods: FoodRepository(db, clock: () => now),
      meals: MealRepository(db, clock: () => now),
      recipes: RecipeRepository(db, clock: () => now),
      newId: () => 'id-${n++}',
      clock: () => now,
    );
    await FoodRepository(db).saveFood(rice, userId: user);
    await FoodRepository(db).saveFood(brown, userId: user);
  });
  tearDown(() => db.close());

  test('recherche : favoris en tête, favori hors base inclus', () async {
    final favs = FavoriteRepository(db, clock: () => now);
    await favs.addFood(
      FavoriteFood.fromFood(userId: user, food: brown, now: now),
    );
    await favs.addFood(
      FavoriteFood.fromFood(userId: user, food: offOnly, now: now),
    );
    final found = await service.search(user, 'riz');
    expect([for (final f in found) f.id], ['off-1', 'brown', 'rice']);
  });

  test(
    'suggestions : récents sur 30 jours, recettes favorites existantes',
    () async {
      final meals = MealRepository(db, clock: () => now);
      await meals.saveMeal(meal(DateTime.utc(2026, 12, 19), rice, 150));
      await meals.saveMeal(meal(DateTime.utc(2026, 11, 1), brown, 150));
      await RecipeRepository(db).saveRecipe(
        Recipe(
          id: 'r1',
          userId: user,
          name: 'Riz cantonais',
          ingredients: [
            MealItem.fromFood(id: 'ri1', food: rice, quantity: 200),
          ],
          createdAt: now,
          updatedAt: now,
        ),
      );
      final favs = FavoriteRepository(db, clock: () => now);
      await favs.addRecipe(user, 'r1');
      await favs.addRecipe(user, 'supprimee');

      // Repas du jour local, alors que l'horloge UTC est encore à la veille.
      await meals.saveMeal(meal(DateTime.utc(2026, 12, 21), brown, 100));
      final s = await service.suggestions(
        user,
        today: DateTime.utc(2026, 12, 21),
      );
      expect([for (final r in s.recents) r.foodId], ['brown', 'rice']);
      expect(s.favoriteRecipes.single.name, 'Riz cantonais');
    },
  );

  test('réutiliser un repas : copie enregistrée au journal', () async {
    final source = meal(DateTime.utc(2026, 12, 19), rice, 150);
    await MealRepository(db).saveMeal(source);
    final copy = await service.reuseMeal(
      source,
      date: DateTime.utc(2026, 12, 20),
      type: MealType.dinner,
    );
    final today = await MealRepository(
      db,
    ).mealsOn(user, DateTime.utc(2026, 12, 20));
    expect(today.single.id, copy.id);
    expect(today.single.items.single.quantity, 150);
  });
}
