import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 20);
  var n = 0;

  Meal meal(int daysAgo, double kcal) {
    final date = today.subtract(Duration(days: daysAgo));
    return Meal(
      id: 'm${n++}',
      userId: 'u1',
      date: date,
      type: MealType.lunch,
      items: [
        MealItem(
          id: 'i${n++}',
          foodId: 'f',
          foodName: 'f',
          macrosPer100: Macros(
            calories: kcal,
            protein: 0,
            carbohydrates: 0,
            fat: 0,
          ),
          quantity: 100,
        ),
      ],
      createdAt: date,
      updatedAt: date,
    );
  }

  WeightHistory weigh(int daysAgo, double kg) => WeightHistory(
    id: 'w${n++}',
    userId: 'u1',
    weight: kg,
    measuredAt: today.subtract(Duration(days: daysAgo)),
  );

  test('dépense = apport − énergie déstockée (pente des pesées)', () {
    // 2 000 kcal saisies, −0,5 kg par semaine : ≈ 2 000 + 0,0714 × 7 700.
    final m = measureExpenditure(
      meals: [for (var d = 1; d <= 28; d++) meal(d, 2000)],
      weights: [for (var d = 1; d <= 28; d += 2) weigh(d, 80 + d * 0.5 / 7)],
      today: today,
    )!;
    expect(m.weightChangeKgPerWeek, closeTo(-0.5, 1e-9));
    expect(m.kcalPerDay, closeTo(2550, 1));
    expect(m.loggedDays, 28);
  });

  test('données insuffisantes ou journées incomplètes : rien', () {
    final weights = [for (var d = 1; d <= 28; d += 2) weigh(d, 80)];
    expect(
      measureExpenditure(
        meals: [for (var d = 1; d <= 10; d++) meal(d, 2000)],
        weights: weights,
        today: today,
      ),
      isNull,
    );
    expect(
      measureExpenditure(
        meals: [for (var d = 1; d <= 28; d++) meal(d, 600)],
        weights: weights,
        today: today,
        minimumDayCalories: 1000,
      ),
      isNull,
    );
  });
}
