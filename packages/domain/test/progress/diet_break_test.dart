import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 20);
  var n = 0;

  UserGoal goal({
    GoalType type = GoalType.cut,
    DateTime? start,
    DateTime? breakStart,
    bool achieved = false,
  }) => UserGoal(
    id: 'g1',
    userId: 'u1',
    type: type,
    targetWeight: 60,
    targetWeightAchieved: achieved,
    startDate: start ?? DateTime.utc(2026, 10, 1),
    dietBreakStartDate: breakStart,
  );

  /// Une pesée tous les 3 jours sur 21 jours, perte de [kgPerWeek].
  List<WeightHistory> weighIns(double kgPerWeek) => [
    for (var d = 21; d >= 1; d -= 3)
      WeightHistory(
        id: 'w${n++}',
        userId: 'u1',
        weight: 70 - kgPerWeek * (21 - d) / 7,
        measuredAt: today.subtract(Duration(days: d)),
      ),
  ];

  test('stagnation de 3 semaines en sèche : constat', () {
    final f = detectCutStall(
      goal: goal(),
      weights: weighIns(0.05),
      today: today,
    )!;
    expect(f.weightChangeKgPerWeek, closeTo(-0.05, 1e-9));
    expect(f.weighIns, 7);
    expect(f.from, DateTime.utc(2026, 11, 29));
    expect(f.to, today);
  });

  test('perte suffisante, ou pas une sèche : aucun constat', () {
    expect(
      detectCutStall(goal: goal(), weights: weighIns(0.3), today: today),
      isNull,
    );
    for (final type in [GoalType.bulk, GoalType.maintenance]) {
      expect(
        detectCutStall(
          goal: goal(type: type),
          weights: weighIns(0),
          today: today,
        ),
        isNull,
      );
    }
    expect(
      detectCutStall(
        goal: goal(achieved: true),
        weights: weighIns(0),
        today: today,
      ),
      isNull,
    );
  });

  test('sèche trop récente ou pesées insuffisantes : aucun constat', () {
    expect(
      detectCutStall(
        goal: goal(start: DateTime.utc(2026, 12, 10)),
        weights: weighIns(0),
        today: today,
      ),
      isNull,
    );
    expect(
      detectCutStall(
        goal: goal(),
        weights: weighIns(0).take(5).toList(),
        today: today,
      ),
      isNull,
    );
  });

  test('pas de nouveau constat dans les 3 semaines après un diet break', () {
    // Diet break du 20 au 29 novembre : la période doit commencer après.
    expect(
      detectCutStall(
        goal: goal(breakStart: DateTime.utc(2026, 11, 20)),
        weights: weighIns(0),
        today: today,
      ),
      isNull,
    );
    expect(
      detectCutStall(
        goal: goal(breakStart: DateTime.utc(2026, 11, 19)),
        weights: weighIns(0),
        today: today,
      ),
      isNotNull,
    );
  });

  test('jours du diet break : 10 jours, sèche seulement', () {
    final g = goal(breakStart: DateTime.utc(2026, 12, 21));
    expect(g.dietBreakEndDate, DateTime.utc(2026, 12, 31));
    expect(g.isDietBreakDay(DateTime.utc(2026, 12, 20)), isFalse);
    expect(g.isDietBreakDay(DateTime.utc(2026, 12, 21)), isTrue);
    expect(g.isDietBreakDay(DateTime.utc(2026, 12, 30)), isTrue);
    expect(g.isDietBreakDay(DateTime.utc(2026, 12, 31)), isFalse);
    expect(
      goal(
        type: GoalType.bulk,
        breakStart: DateTime.utc(2026, 12, 21),
      ).isDietBreakDay(DateTime.utc(2026, 12, 21)),
      isFalse,
    );
  });

  test('planning : maintien pendant le diet break, sèche ensuite', () {
    const planner = NutritionPlanningService();
    final profile = UserProfile(
      userId: 'u1',
      birthDate: DateTime.utc(1990, 1, 1),
      height: 165,
      gender: Gender.female,
      activityLevel: ActivityLevel.lightlyActive,
      createdAt: today,
      updatedAt: today,
    );
    // Lundi 28 décembre ; diet break du 21 au 30 : lundi, mardi et mercredi.
    final r = planner.planWeek(
      weekStart: DateTime.utc(2026, 12, 28),
      profile: profile,
      goal: goal(breakStart: DateTime.utc(2026, 12, 21)),
      currentWeightKg: 70,
      plannedDays: const [],
    );
    expect(r.usesDietBreak, isTrue);
    final maintenance = r.calculation.maintenanceCaloriesKcal;
    expect(r.days[0].caloriesKcal, closeTo(maintenance, 1e-6));
    expect(r.days[1].caloriesKcal, closeTo(maintenance, 1e-6));
    expect(r.days[2].caloriesKcal, closeTo(maintenance, 1e-6));
    expect(
      r.days[3].caloriesKcal,
      closeTo(r.calculation.targetCaloriesKcal, 1e-6),
    );
    expect(r.days[3].caloriesKcal, lessThan(maintenance));
  });

  test('dépense mesurée faussée pendant le diet break et 7 jours après', () {
    // Diet break du 21 au 30 décembre ; poids stabilisé dès le 7 janvier.
    final g = goal(breakStart: DateTime.utc(2026, 12, 21));
    bool distorts(DateTime from, DateTime to) =>
        dietBreakDistortsWeights(g, from, to);
    expect(
      distorts(DateTime.utc(2026, 11, 23), DateTime.utc(2026, 12, 21)),
      isFalse,
    );
    expect(
      distorts(DateTime.utc(2026, 11, 24), DateTime.utc(2026, 12, 22)),
      isTrue,
    );
    expect(
      distorts(DateTime.utc(2027, 1, 6), DateTime.utc(2027, 2, 3)),
      isTrue,
    );
    expect(
      distorts(DateTime.utc(2027, 1, 7), DateTime.utc(2027, 2, 4)),
      isFalse,
    );
    expect(
      dietBreakDistortsWeights(
        goal(),
        DateTime.utc(2026, 11, 24),
        DateTime.utc(2026, 12, 22),
      ),
      isFalse,
    );
  });
}
