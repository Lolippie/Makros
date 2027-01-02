import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

/// Réglages de « Profil et objectifs » (décisions du 2 janvier 2027).
void main() {
  const planner = NutritionPlanningService();
  final monday = DateTime.utc(2027, 1, 4);
  final at = DateTime.utc(2027);

  UserProfile profile({
    double height = 168,
    int born = 1998,
    Gender gender = Gender.female,
    ActivityLevel level = ActivityLevel.lightlyActive,
    double? maintenance,
    bool varies = true,
    bool pregnant = false,
  }) => UserProfile(
    userId: 'u',
    birthDate: DateTime.utc(born, 3, 14),
    height: height,
    gender: gender,
    activityLevel: level,
    maintenanceKcal: maintenance,
    variesWithSport: varies,
    pregnantOrBreastfeeding: pregnant,
    createdAt: at,
    updatedAt: at,
  );

  UserGoal goal({
    GoalType type = GoalType.cut,
    double? percent,
    double? protein,
    double? fat,
  }) => UserGoal(
    id: 'g',
    userId: 'u',
    type: type,
    calorieAdjustmentPercentage: percent,
    proteinGramsPerKg: protein,
    fatGramsPerKg: fat,
    startDate: monday,
  );

  const gym = UsualSport(
    sportType: SportType.gym,
    intensity: ActivityIntensity.moderate,
    durationMinutes: 60,
    weekdays: [1, 3, 5],
  );

  NutritionPlanningResult plan(
    UserProfile p,
    UserGoal g, {
    double kg = 64,
    List<UsualSport> sport = const [gym],
  }) {
    var id = 0;
    return planner.planWeek(
      weekStart: monday,
      profile: p,
      goal: g,
      currentWeightKg: kg,
      plannedDays: usualWeekDays(
        sport,
        weekStart: monday,
        weekPlanId: 'w',
        newId: () => '${id++}',
      ),
    );
  }

  double average(NutritionPlanningResult r) =>
      r.days.fold(0.0, (t, d) => t + d.caloriesKcal) / 7;

  test('exemple de la maquette : repos, journée et sport', () {
    final c = plan(profile(), goal()).calculation;
    expect(c.restingEnergyExpenditureKcal, 1389); // 28 ans
    expect(c.dailyBaselineCaloriesKcal, 1389 * 1.5);
    expect(c.averageDailyExerciseCaloriesKcal, closeTo(54, .01));
    expect(c.targetCaloriesKcal, closeTo((1389 * 1.5 + 54) * .85, .01));
  });

  test('maintien indiqué : remplace l\'estimation, sport compris', () {
    final c = plan(profile(maintenance: 2300), goal()).calculation;
    expect(c.maintenanceCaloriesKcal, 2300);
    expect(c.targetCaloriesKcal, closeTo(1955, 1e-6));
    expect(c.formulaMaintenanceKcal, closeTo(1389 * 1.5 + 54, .01));
  });

  test('aucun jour sous le plancher, moyenne de la semaine gardée', () {
    for (final born in [1961, 1985, 2000]) {
      for (final level in ActivityLevel.values) {
        for (final percent in [10.0, 20.0, 25.0]) {
          for (final minutes in [30, 120, 300]) {
            final r = plan(
              profile(born: born, level: level, height: 160),
              goal(percent: percent),
              sport: [
                UsualSport(
                  sportType: SportType.running,
                  intensity: ActivityIntensity.high,
                  durationMinutes: minutes,
                  weekdays: const [2, 6],
                ),
              ],
            );
            final c = r.calculation;
            expect(average(r), closeTo(c.targetCaloriesKcal, 1e-6));
            for (final d in r.days) {
              expect(
                d.caloriesKcal,
                greaterThanOrEqualTo(c.minimumCaloriesKcal - 1e-6),
              );
            }
          }
        }
      }
    }
  });

  test('même cible tous les jours : rien n\'est redistribué', () {
    final varied = plan(profile(), goal());
    final flat = plan(profile(varies: false), goal());
    expect(flat.days.map((d) => d.caloriesKcal.round()).toSet(), hasLength(1));
    expect(average(flat), closeTo(average(varied), 1e-6));
    expect(
      varied.days[0].caloriesKcal,
      greaterThan(varied.days[1].caloriesKcal),
    );
    expect(flat.days[0].exerciseCaloriesKcal, greaterThan(0));
  });

  test('protéines et lipides choisis', () {
    final day = plan(profile(), goal(protein: 1.5, fat: 1.1)).days.first;
    expect(day.proteinGrams, closeTo(96, 1e-9));
    expect(day.fatGrams, closeTo(70.4, 1e-9));
    expect(goal(protein: 1.5).isValid, isFalse);
    expect(goal(protein: 3.5, fat: 1).isValid, isFalse);
    expect(goal(protein: 1, fat: 1).validationIssues, [
      UserGoalValidationIssue.invalidMacroRatios,
    ]);
  });

  test('maigreur ou grossesse : aucune perte de poids', () {
    expect(weightLossBlock(profile(), 64), isNull);
    expect(weightLossBlock(profile(), 52), WeightLossBlock.underweight);
    expect(
      weightLossBlock(profile(pregnant: true), 64),
      WeightLossBlock.pregnancy,
    );
    final c = plan(profile(), goal(), kg: 52).calculation;
    expect(c.deficitBlocked, isTrue);
    expect(c.targetCaloriesKcal, c.maintenanceCaloriesKcal);
    final bulk = plan(profile(), goal(type: GoalType.bulk), kg: 52);
    expect(bulk.calculation.deficitBlocked, isFalse);
  });

  test('poids visé : limite basse et sens de l\'objectif', () {
    TargetWeightIssue? issue(GoalType type, double? target) =>
        targetWeightIssue(
          type: type,
          targetWeightKg: target,
          weightKg: 64,
          heightCm: 168,
        );
    expect(issue(GoalType.cut, null), isNull);
    expect(issue(GoalType.cut, 58), isNull);
    expect(issue(GoalType.cut, 52), TargetWeightIssue.tooLow);
    expect(issue(GoalType.cut, 64), TargetWeightIssue.notBelowCurrent);
    expect(issue(GoalType.bulk, 64), TargetWeightIssue.notAboveCurrent);
    expect(issue(GoalType.maintenance, 20), isNull);
  });

  test('semaine habituelle : séances regroupées, puis décalées', () {
    var id = 0;
    final days = usualWeekDays(
      const [gym, gym],
      weekStart: monday,
      weekPlanId: 'w',
      newId: () => '${id++}',
    );
    expect(days.map((d) => d.sessions.length), [2, 2, 2]);
    final back = usualSportsOf(days);
    expect(back, hasLength(2));
    expect(back.first.weekdays, [1, 3, 5]);
    expect(back.first.weeklyMinutes, 180);

    final later = repeatedWeekDays(
      WeekPlan(
        id: 'w',
        userId: 'u',
        weekStart: monday,
        days: days,
        createdAt: at,
        updatedAt: at,
      ),
      DateTime.utc(2027, 2, 1),
    );
    expect(later.first.date, DateTime.utc(2027, 2, 1));
    expect(later.last.date, DateTime.utc(2027, 2, 5));
  });
}
