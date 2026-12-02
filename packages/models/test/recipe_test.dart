import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2);
  const rice = Food(
    id: 'rice',
    name: 'Riz',
    macros: Macros(
      calories: 130,
      protein: 2.7,
      carbohydrates: 28,
      fat: 0.3,
      fiber: 0.4,
    ),
  );

  Recipe recipe({int servings = 2}) => Recipe(
    id: 'r1',
    userId: 'u1',
    name: 'Bol de riz',
    ingredients: [MealItem.fromFood(id: 'i1', food: rice, quantity: 200)],
    servings: servings,
    createdAt: now,
    updatedAt: now,
  );

  test('total et portion d’une recette', () {
    final r = recipe();
    expect(r.totalMacros.calories, closeTo(260, 1e-9));
    expect(r.macrosPerServing!.calories, closeTo(130, 1e-9));
    expect(r.macrosPerServing!.fiber, closeTo(0.4, 1e-9));
    expect(r.hasPreparation, isFalse);
  });

  test('portions invalides : pas de valeur par portion', () {
    expect(recipe(servings: 0).macrosPerServing, isNull);
  });
}
