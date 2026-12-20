import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20, 8);
  const rice = Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3);
  var n = 0;
  String newId() => 'id-${n++}';

  MealItem item(String foodId, double qty) => MealItem(
    id: newId(),
    foodId: foodId,
    foodName: foodId,
    macrosPer100: rice,
    quantity: qty,
  );

  Meal meal(int day, List<MealItem> items) => Meal(
    id: newId(),
    userId: 'u1',
    date: DateTime.utc(2026, 12, day),
    type: MealType.lunch,
    items: items,
    createdAt: at,
    updatedAt: at,
  );

  test('récents : fréquence, puis récence ; dernière quantité gardée', () {
    final recents = recentFoods([
      meal(18, [item('riz', 100), item('riz', 50), item('poulet', 150)]),
      meal(19, [item('skyr', 150)]),
      meal(17, [item('riz', 80), item('poulet', 120)]),
      meal(20, [item('poulet', 200)]),
    ]);
    expect([for (final r in recents) r.foodId], ['poulet', 'riz', 'skyr']);
    expect(recents.first.count, 3);
    expect(recents.first.lastItem.quantity, 200);
    expect(recents.first.lastEaten, DateTime.utc(2026, 12, 20));
    // Deux fois dans le même repas : compté une fois.
    expect(recents[1].count, 2);
    expect(
      recentFoods([
        meal(18, [item('a', 1), item('b', 1)]),
      ], limit: 1),
      hasLength(1),
    );
  });

  test('copie de repas : valeurs d’origine, nouveaux identifiants', () {
    final source = meal(18, [item('riz', 100)]);
    final copy = copyMeal(
      source,
      mealId: 'copy',
      date: DateTime.utc(2026, 12, 21, 15),
      type: MealType.dinner,
      newItemId: newId,
      now: at,
    );
    expect(copy.id, 'copy');
    expect(copy.date, DateTime.utc(2026, 12, 21));
    expect(copy.type, MealType.dinner);
    expect(copy.items.single.id, isNot(source.items.single.id));
    expect(copy.items.single.quantity, 100);
    expect(
      copy.items.single.macrosPer100,
      same(source.items.single.macrosPer100),
    );
    expect(
      () => copyMeal(
        meal(18, const []),
        mealId: 'x',
        date: at,
        type: MealType.lunch,
        newItemId: newId,
        now: at,
      ),
      throwsArgumentError,
    );
  });

  test('favoris en tête, ordre conservé', () {
    Food food(String id) => Food(id: id, name: id, macros: rice);
    final ranked = favoritesFirst(
      [food('a'), food('b'), food('c'), food('d')],
      {'c', 'a'},
    );
    expect([for (final f in ranked) f.id], ['a', 'c', 'b', 'd']);
  });
}
