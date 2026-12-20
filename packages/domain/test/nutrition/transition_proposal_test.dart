import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 23);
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

  test('départ : apport réel des 7 derniers jours saisis', () {
    final p = transitionStartingPoint(
      meals: [
        meal(0, 5000), // aujourd'hui : exclu
        for (var d = 1; d <= 7; d++) meal(d, 2000),
        meal(9, 900), // 8e jour saisi : hors fenêtre
        meal(3, 200), // même jour : additionné
      ],
      today: today,
      previousTargetCalories: 1500,
    )!;
    expect(p.source, TransitionStartSource.intake);
    expect(p.days, 7);
    expect(p.calories, closeTo(2000 + 200 / 7, 0.01));
  });

  test('moins de 4 jours saisis : ancienne cible, sinon rien', () {
    final meals = [meal(1, 2000), meal(2, 2000), meal(40, 2000)];
    final p = transitionStartingPoint(
      meals: meals,
      today: today,
      previousTargetCalories: 1800,
    )!;
    expect(p.source, TransitionStartSource.previousTarget);
    expect(p.calories, 1800);
    expect(transitionStartingPoint(meals: meals, today: today), isNull);
  });

  test('transition proposée à partir de 200 kcal d\'écart', () {
    NutritionTransition? propose(double from, double to) => transitionBetween(
      id: 't1',
      goalId: 'g1',
      startingCalories: from,
      targetCalories: to,
      startDate: today,
    );
    expect(propose(1800, 1950), isNull);
    final t = propose(1600, 2050)!;
    expect(t.stepCalories, 100);
    expect(t.stepDurationDays, 7);
    expect(t.status, NutritionTransitionStatus.pending);
    const service = NutritionTransitionService();
    expect(
      service.calculateCaloriesAtDate(
        transition: t,
        date: today.add(const Duration(days: 14)),
      ),
      1800,
    );
    expect(
      service.calculateCaloriesAtDate(
        transition: t,
        date: today.add(const Duration(days: 70)),
      ),
      2050,
    );
  });
  test('journées incomplètes ignorées, départ jamais sous le plancher', () {
    final meals = [
      for (var d = 1; d <= 4; d++) meal(d, 1100),
      for (var d = 5; d <= 7; d++) meal(d, 300), // à moitié saisies
    ];
    final p = transitionStartingPoint(
      meals: meals,
      today: today,
      targetCalories: 2000,
      minimumCalories: 1200,
    )!;
    expect(p.days, 4);
    expect(p.calories, 1200);
    expect(p.raisedToMinimum, isTrue);
  });
}
