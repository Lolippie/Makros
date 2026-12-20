import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  var n = 0;

  MealItem item({
    double kcal = 1000,
    double? fiber,
    SecondaryNutrients? secondary,
    double quantity = 100,
  }) => MealItem(
    id: 'i${n++}',
    foodId: 'f',
    foodName: 'f',
    macrosPer100: Macros(
      calories: kcal,
      protein: 0,
      carbohydrates: 0,
      fat: 0,
      fiber: fiber,
    ),
    quantity: quantity,
    secondaryPer100: secondary,
  );

  Meal meal(int day, List<MealItem> items) => Meal(
    id: 'm${n++}',
    userId: 'u1',
    date: DateTime.utc(2026, 12, day),
    type: MealType.lunch,
    items: items,
    createdAt: DateTime.utc(2026, 12, day),
    updatedAt: DateTime.utc(2026, 12, day),
  );

  test('moyennes par jour saisi, comparées aux repères', () {
    const full = SecondaryNutrients(sugars: 30, saturatedFat: 30, salt: 4);
    final summary = secondaryIntake(
      meals: [
        meal(1, [item(fiber: 10, secondary: full)]),
        meal(1, [item(fiber: 10, secondary: full)]),
        meal(2, [item(fiber: 20, secondary: full, quantity: 200)]),
      ],
    );

    expect(summary.loggedDays, 2);
    // 2 000 kcal par jour en moyenne.
    expect(summary.salt.gramsPerDay, 8);
    expect(summary.salt.reference, 5);
    expect(summary.salt.comparison, NutritionComparison.exceeded);
    expect(summary.sugars.gramsPerDay, 60);
    expect(summary.sugars.reference, isNull);
    expect(summary.sugars.comparison, NutritionComparison.unknown);
    expect(summary.saturatedFat.gramsPerDay, 60);
    expect(summary.saturatedFat.reference, closeTo(2000 * 0.1 / 9, 1e-9));
    expect(summary.fiber.gramsPerDay, 30);
    expect(summary.fiber.reference, 30);
    expect(summary.fiber.comparison, NutritionComparison.reached);
    expect(summary.salt.coverage, 1);
  });

  test('couverture insuffisante : pas de moyenne', () {
    final summary = secondaryIntake(
      meals: [
        meal(1, [
          item(kcal: 700, secondary: const SecondaryNutrients(salt: 1)),
          item(kcal: 300),
        ]),
      ],
    );

    expect(summary.salt.coverage, closeTo(0.7, 1e-9));
    expect(summary.salt.gramsPerDay, isNull);
    expect(summary.salt.comparison, NutritionComparison.unknown);
    expect(summary.fiber.coverage, 0);
  });

  test('couverture suffisante mais partielle : minimum compté', () {
    final summary = secondaryIntake(
      meals: [
        meal(1, [
          item(kcal: 900, secondary: const SecondaryNutrients(salt: 2)),
          item(kcal: 100),
        ]),
      ],
    );

    expect(summary.salt.coverage, closeTo(0.9, 1e-9));
    expect(summary.salt.gramsPerDay, 2);
    expect(summary.salt.comparison, NutritionComparison.below);
  });

  test('aucun repas : rien de connu', () {
    final summary = secondaryIntake(meals: const []);

    expect(summary.loggedDays, 0);
    expect(summary.salt.gramsPerDay, isNull);
    expect(summary.saturatedFat.reference, isNull);
    expect(summary.fiber.comparison, NutritionComparison.unknown);
  });
}
