import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  const service = NutritionCalculatorService();
  final day = DateTime.utc(2026, 12, 20);

  UserProfile profile({
    Gender gender = Gender.female,
    DateTime? birthDate,
    double height = 155,
    bool pregnant = false,
  }) => UserProfile(
    userId: 'u1',
    birthDate: birthDate ?? DateTime.utc(1990, 1, 1),
    height: height,
    gender: gender,
    activityLevel: ActivityLevel.sedentary,
    pregnantOrBreastfeeding: pregnant,
    createdAt: day,
    updatedAt: day,
  );

  UserGoal goal({GoalType type = GoalType.cut, double? percentage}) => UserGoal(
    id: 'g1',
    userId: 'u1',
    type: type,
    startDate: DateTime.utc(2026, 1, 1),
    calorieAdjustmentPercentage: percentage,
  );

  NutritionCalculationResult calc(
    UserProfile p,
    UserGoal g, {
    double weight = 50,
    double correction = 0,
  }) => service.calculate(
    profile: p,
    goal: g,
    currentWeightKg: weight,
    plannedDays: const [],
    referenceDate: day,
    maintenanceCorrectionKcal: correction,
  );

  test('plancher : jamais sous 1 200 kcal (femme) ni sous le repos', () {
    // 50 kg, 155 cm, 36 ans : repos ≈ 1 108 kcal, maintien ≈ 1 330 kcal ;
    // −25 % donnerait ≈ 997 kcal.
    final r = calc(profile(), goal(percentage: 25));
    expect(r.floorApplied, isTrue);
    expect(r.targetCaloriesKcal, 1200);
    expect(r.minimumCaloriesKcal, 1200);
  });

  test('déficit plafonné à 25 %', () {
    expect(() => calc(profile(), goal(percentage: 26)), throwsArgumentError);
  });

  test('réservé aux adultes', () {
    expect(
      () => calc(profile(birthDate: DateTime.utc(2010, 1, 1)), goal()),
      throwsArgumentError,
    );
  });

  test('grossesse ou allaitement : pas de déficit', () {
    final r = calc(profile(pregnant: true), goal(), weight: 65);
    expect(r.deficitBlocked, isTrue);
    expect(r.adjustmentPercentage, 0);
    expect(r.targetCaloriesKcal, closeTo(r.maintenanceCaloriesKcal, 1e-9));
  });

  test('correction par la dépense mesurée, bornée à ±15 %', () {
    final base = calc(profile(), goal(type: GoalType.maintenance), weight: 65);
    final up = calc(
      profile(),
      goal(type: GoalType.maintenance),
      weight: 65,
      correction: 1000,
    );
    expect(
      up.maintenanceCaloriesKcal,
      closeTo(base.maintenanceCaloriesKcal * 1.15, 1e-9),
    );
    expect(
      up.maintenanceCorrectionKcal,
      closeTo(base.maintenanceCaloriesKcal * 0.15, 1e-9),
    );
  });

  test('obésité : protéines sur un poids ajusté', () {
    expect(macroReferenceWeightKg(weightKg: 70, heightCm: 175), 70);
    // 120 kg, 1,75 m (IMC 39) : 76,6 + 0,4 × 43,4 ≈ 94 kg.
    expect(
      macroReferenceWeightKg(weightKg: 120, heightCm: 175),
      closeTo(93.9, 0.1),
    );
  });

  test('transition : jamais sous le plancher', () {
    const planner = NutritionPlanningService();
    final monday = DateTime.utc(2026, 12, 21);
    final r = planner.planWeek(
      weekStart: monday,
      profile: profile(),
      goal: goal(type: GoalType.maintenance),
      currentWeightKg: 50,
      plannedDays: const [],
      transition: NutritionTransition(
        id: 't1',
        userGoalId: 'g1',
        startingCalories: 800,
        targetCalories: 1400,
        stepCalories: 100,
        stepDurationDays: 7,
        startDate: monday,
      ),
    );
    expect(r.days.first.caloriesKcal, 1200);
  });
}
