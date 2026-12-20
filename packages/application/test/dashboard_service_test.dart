import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  const user = 'u1';
  final today = DateTime.utc(2026, 12, 20);
  const goal = Macros(
    calories: 2000,
    protein: 130,
    carbohydrates: 220,
    fat: 60,
  );
  late MakrosDatabase db;
  late DashboardService service;
  var n = 0;

  Future<void> eat(DateTime date, Macros macros) =>
      MealRepository(db, clock: () => date).saveMeal(
        Meal(
          id: 'm${n++}',
          userId: user,
          date: date,
          type: MealType.lunch,
          items: [
            MealItem(
              id: 'i${n++}',
              foodId: 'f',
              foodName: 'f',
              macrosPer100: macros,
              quantity: 100,
            ),
          ],
          createdAt: date,
          updatedAt: date,
        ),
      );

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    service = DashboardService(
      targets: DailyTargetRepository(db),
      meals: MealRepository(db),
      measurements: MeasurementRepository(db),
    );
    final from = today.subtract(const Duration(days: 7));
    await DailyTargetRepository(db).saveSnapshots([
      for (var i = 0; i < 8; i++)
        DailyTargetSnapshot(
          userId: user,
          date: from.add(Duration(days: i)),
          target: goal,
          feasibility: TargetFeasibility.valid,
          caloriesKcal: 2000,
          referenceCaloriesKcal: 2000,
          exerciseCaloriesKcal: 0,
          calculationVersion: 'test',
          computedAt: from,
        ),
    ], today: from);
  });
  tearDown(() => db.close());

  test('7 jours jusqu’à hier : verdicts et corps', () async {
    await eat(DateTime.utc(2026, 12, 18), goal);
    await eat(DateTime.utc(2026, 12, 19), goal);
    await eat(
      DateTime.utc(2026, 12, 17),
      const Macros(calories: 1000, protein: 40, carbohydrates: 100, fat: 30),
    );
    await eat(today, goal); // aujourd'hui : hors période
    await MeasurementRepository(db).saveWeight(
      WeightHistory(id: 'w1', userId: user, weight: 68, measuredAt: today),
    );

    final dashboard = await service.build(user, today: today);
    expect(dashboard.from, DateTime.utc(2026, 12, 13));
    expect(dashboard.to, DateTime.utc(2026, 12, 19));
    final nutrition = dashboard.nutrition;
    expect(nutrition.days, hasLength(7));
    expect(nutrition.count(DashboardDayOutcome.succeeded), 2);
    expect(nutrition.count(DashboardDayOutcome.missed), 1);
    expect(nutrition.count(DashboardDayOutcome.notLogged), 4);
    expect(nutrition.currentStreak, 2);
    expect(dashboard.body.weightKg!.latest, 68);
  });
}
