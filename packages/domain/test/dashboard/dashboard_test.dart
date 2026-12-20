import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 20);
  const target = Macros(
    calories: 2000,
    protein: 130,
    carbohydrates: 220,
    fat: 60,
  );
  const service = DailyNutritionService();
  var n = 0;

  DailyNutritionResult day(
    int dayOfMonth, {
    Macros? eaten,
    Macros? goal = target,
    bool validated = false,
  }) {
    final date = DateTime.utc(2026, 12, dayOfMonth);
    final meals = eaten == null
        ? const <Meal>[]
        : [
            Meal(
              id: 'm${n++}',
              userId: 'u1',
              date: date,
              type: MealType.lunch,
              items: [
                MealItem(
                  id: 'i${n++}',
                  foodId: 'f',
                  foodName: 'f',
                  macrosPer100: eaten,
                  quantity: 100,
                ),
              ],
              createdAt: date,
              updatedAt: date,
            ),
          ];
    return service.calculate(
      userId: 'u1',
      date: date,
      meals: meals,
      fallbackTarget: goal,
      asOf: today,
      manualValidation: validated
          ? DailyNutritionValidation(
              userId: 'u1',
              date: date,
              manuallyValidated: true,
            )
          : null,
    );
  }

  test('verdicts, taux, moyennes et séries', () {
    const low = Macros(
      calories: 1200,
      protein: 60,
      carbohydrates: 150,
      fat: 40,
    );
    final dashboard = nutritionDashboard([
      day(19, eaten: target),
      day(13, eaten: target),
      day(14, eaten: target),
      day(15, eaten: low),
      day(16),
      day(17, validated: true),
      day(18, eaten: target, goal: null),
    ]);
    expect(
      [for (final d in dashboard.days) d.$2],
      [
        DashboardDayOutcome.succeeded,
        DashboardDayOutcome.succeeded,
        DashboardDayOutcome.missed,
        DashboardDayOutcome.notLogged,
        DashboardDayOutcome.treatedWithoutMeals,
        DashboardDayOutcome.noTarget,
        DashboardDayOutcome.succeeded,
      ],
    );
    // 3 réussis sur 4 évaluables ; non saisi, traité et sans cible exclus.
    expect(dashboard.successRate, 0.75);
    expect(dashboard.bestStreak, 2);
    expect(dashboard.currentStreak, 1);
    // Moyennes sur les 4 jours avec repas et cible.
    expect(dashboard.averageConsumed!.calories, (2000 * 3 + 1200) / 4);
    // Fibres absentes des étiquettes : inconnues, jamais 0.
    expect(dashboard.averageFiberGrams, isNull);
    expect(dashboard.fiberGoalReached, isNull);
    expect(dashboard.averageTarget!.calories, 2000);
  });

  test('aucun jour évaluable', () {
    final dashboard = nutritionDashboard([day(19)]);
    expect(dashboard.successRate, isNull);
    expect(dashboard.averageConsumed, isNull);
    expect(dashboard.currentStreak, 0);
  });

  test('corps : tendances, masse musculaire dans la dernière unité', () {
    final body = bodyDashboard(
      weights: [
        WeightHistory(
          id: 'w1',
          userId: 'u1',
          weight: 70,
          measuredAt: DateTime.utc(2026, 11, 1),
        ),
        WeightHistory(
          id: 'w2',
          userId: 'u1',
          weight: 68.5,
          measuredAt: DateTime.utc(2026, 12, 19),
        ),
      ],
      bodyFat: const [],
      muscleMass: [
        MuscleMassHistory(
          id: 'm1',
          userId: 'u1',
          value: 38,
          measuredAt: DateTime.utc(2026, 12, 1),
        ),
        MuscleMassHistory(
          id: 'm2',
          userId: 'u1',
          value: 30,
          unit: MuscleMassUnit.kilogram,
          measuredAt: DateTime.utc(2026, 12, 18),
        ),
      ],
      measurements: const [],
      period: const Duration(days: 30),
    );
    expect(body.weightKg!.changeSinceFirst, -1.5);
    expect(body.weightKg!.changeOverWindow, -1.5);
    expect(body.bodyFatPercent, isNull);
    expect(body.muscleMassUnit, MuscleMassUnit.kilogram);
    expect(body.muscleMass!.latest, 30);
    expect(body.waistCm, isNull);
  });
}
