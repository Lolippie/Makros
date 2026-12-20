import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  const skyr = Food(
    id: 'skyr',
    name: 'Skyr',
    macros: Macros(calories: 60, protein: 11, carbohydrates: 4, fat: 0.2),
  );

  PlannedMeal plan({
    String? recipeId,
    double? servings,
    List<MealItem> items = const [],
    DateTime? date,
  }) => PlannedMeal(
    id: 'p1',
    userId: 'u1',
    date: date ?? DateTime(2026, 12, 22, 12, 30),
    type: MealType.lunch,
    recipeId: recipeId,
    recipeServings: servings,
    items: items,
    createdAt: at,
    updatedAt: at,
  );

  final item = MealItem.fromFood(id: 'i1', food: skyr, quantity: 200);

  test('date ramenée au jour civil', () {
    expect(plan(items: [item]).date, DateTime.utc(2026, 12, 22));
  });

  test('recette et portions vont ensemble, portions positives', () {
    expect(() => plan(recipeId: 'r1'), throwsArgumentError);
    expect(() => plan(servings: 1, items: [item]), throwsArgumentError);
    expect(() => plan(recipeId: 'r1', servings: 0), throwsArgumentError);
    expect(
      () => plan(recipeId: 'r1', servings: double.nan),
      throwsArgumentError,
    );
    expect(plan(recipeId: 'r1', servings: 1.5).recipeServings, 1.5);
  });

  test('repas prévu vide refusé', () {
    expect(() => plan(), throwsArgumentError);
  });

  test('recette et aliments libres combinables, non mangé par défaut', () {
    final p = plan(recipeId: 'r1', servings: 1, items: [item]);
    expect(p.items, hasLength(1));
    expect(p.isEaten, isFalse);
  });
}
