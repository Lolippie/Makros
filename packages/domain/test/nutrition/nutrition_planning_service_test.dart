import 'package:makros_models/models.dart';
import 'package:makros_nutrition/nutrition/nutrition_planning_service.dart';
import 'package:makros_nutrition/nutrition/config/nutrition_target_distribution_config.dart';
import 'package:makros_nutrition/nutrition/results/nutrition_target_distribution_result.dart';
import 'package:test/test.dart';

void main() {
  const service = NutritionPlanningService();
  final monday = DateTime.utc(2026, 11, 2);

  UserProfile profile() => UserProfile(
    userId: 'u1',
    birthDate: DateTime(1990, 1, 1),
    height: 175,
    gender: Gender.male,
    activityLevel: ActivityLevel.sedentary,
    createdAt: DateTime(2025),
    updatedAt: DateTime(2025),
  );

  UserGoal goal({GoalType type = GoalType.maintenance}) =>
      UserGoal(id: 'g1', userId: 'u1', type: type, startDate: DateTime(2025));

  PlannedActiveDay day(int offset, {bool active = true}) => PlannedActiveDay(
    id: 'day-$offset',
    weekPlanId: 'week-1',
    date: monday.add(Duration(days: offset)),
    sessions: active
        ? const [
            PlannedSession(
              id: 'run',
              sportType: SportType.running,
              intensity: ActivityIntensity.moderate,
              durationMinutes: 60,
            ),
          ]
        : const [],
  );

  NutritionTransition transition(
    double target, {
    NutritionTransitionStatus status = NutritionTransitionStatus.inProgress,
    DateTime? completedAt,
    DateTime? cancelledAt,
    String goalId = 'g1',
  }) => NutritionTransition(
    id: 't1',
    userGoalId: goalId,
    startingCalories: target - 200,
    targetCalories: target,
    stepCalories: 50,
    stepDurationDays: 2,
    startDate: monday,
    status: status,
    completedAt: completedAt,
    cancelledAt: cancelledAt,
  );

  group('NutritionPlanningService', () {
    test('sans transition : sept jours et budget conservé', () {
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(0), day(2)],
      );
      expect(result.usesTransition, isFalse);
      expect(result.isFeasible, isTrue);
      expect(result.days, hasLength(7));
      expect(
        result.weeklyEnergyBudgetKcal,
        closeTo(7 * result.calculation.targetCaloriesKcal, 1e-7),
      );
      expect(
        result.distribution.weeklyCaloriesKcal,
        closeTo(result.weeklyEnergyBudgetKcal, 1e-7),
      );
      expect(result.days[0].exerciseCaloriesKcal, greaterThan(0));
      expect(result.days[1].exerciseCaloriesKcal, 0);
    });

    test('sport : moyenne retirée puis séance réintroduite une seule fois', () {
      const noCycling = MacroDistributionPreferences(
        carbCyclingAmplitudePercentage: 0,
      );
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(0)],
        preferences: noCycling,
      );
      final session = result.days[0].exerciseCaloriesKcal;
      final average = session / 7;
      final base = result.calculation.targetCaloriesKcal;
      expect(
        result.calculation.weeklyExerciseCaloriesKcal,
        closeTo(session, 1e-8),
      );
      expect(
        result.days[0].caloriesKcal,
        closeTo(base + session - average, 1e-7),
      );
      expect(result.days[1].caloriesKcal, closeTo(base - average, 1e-7));
    });

    test('transition : calories applicables à chaque date', () {
      final initial = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
      );
      final target = initial.calculation.targetCaloriesKcal;
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
        transition: transition(target),
      );
      expect(result.usesTransition, isTrue);
      expect(result.days[0].caloriesKcal, closeTo(target - 200, 1e-8));
      expect(result.days[1].caloriesKcal, closeTo(target - 200, 1e-8));
      expect(result.days[2].caloriesKcal, closeTo(target - 150, 1e-8));
      expect(result.days[6].caloriesKcal, closeTo(target - 50, 1e-8));
    });

    test('transition et sport : budget hebdomadaire conservé', () {
      final initial = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(1), day(4)],
      );
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(1), day(4)],
        transition: transition(initial.calculation.targetCaloriesKcal),
      );
      final target = initial.calculation.targetCaloriesKcal;
      final expectedBudget =
          2 * (target - 200) +
          2 * (target - 150) +
          2 * (target - 100) +
          (target - 50);
      expect(result.weeklyEnergyBudgetKcal, closeTo(expectedBudget, 1e-7));
      expect(
        result.distribution.weeklyCaloriesKcal,
        closeTo(expectedBudget, 1e-7),
      );
    });

    test('refuse une transition liée à un autre objectif', () {
      expect(
        () => service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: const [],
          transition: transition(2000, goalId: 'another-goal'),
        ),
        throwsArgumentError,
      );
    });

    test('transition en écart : appliquée à la cible de la semaine', () {
      // Cible de transition différente (autre semaine, autres séances) :
      // seul l'écart restant compte (décision du 20 décembre 2026).
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
        transition: transition(5000),
      );
      final target = result.calculation.targetCaloriesKcal;
      expect(result.days[0].caloriesKcal, closeTo(target - 200, 1e-8));
      expect(result.days[6].caloriesKcal, closeTo(target - 50, 1e-8));
    });

    test('refuse un début de semaine non lundi', () {
      expect(
        () => service.planWeek(
          weekStart: monday.add(const Duration(days: 1)),
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: const [],
        ),
        throwsArgumentError,
      );
    });

    test(
      'signale les macros irréalisables sans produire de macros négatives',
      () {
        final result = service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: const [],
          preferences: const MacroDistributionPreferences(
            mode: NutritionRecommendationMode.custom,
            proteinGramsPerKg: 10,
            fatGramsPerKg: 5,
          ),
        );
        expect(result.isFeasible, isFalse);
        // A2 : les journées insuffisantes restent visibles, sans grammes.
        expect(result.days, hasLength(7));
        expect(result.days.every((d) => d.targetMacros == null), isTrue);
        expect(
          result.weeklyEnergyBudgetKcal,
          closeTo(7 * result.calculation.targetCaloriesKcal, 1e-7),
        );
        expect(
          result.distribution.issues,
          contains(NutritionDistributionIssue.insufficientCaloriesForMacros),
        );
      },
    );

    test('refuse une date de référence extérieure à la semaine', () {
      expect(
        () => service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: const [],
          referenceDate: monday.subtract(const Duration(days: 1)),
        ),
        throwsArgumentError,
      );
    });

    test('accepte une date de référence en milieu de semaine', () {
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
        referenceDate: monday.add(const Duration(days: 3)),
      );
      expect(result.days, hasLength(7));
    });

    test('refuse deux séances sur le même jour civil', () {
      expect(
        () => service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: [day(0), day(0)],
        ),
        throwsArgumentError,
      );
    });

    test('refuse un planning de la semaine précédente', () {
      expect(
        () => service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: [day(-1)],
        ),
        throwsArgumentError,
      );
    });

    test('sans séances : calories journalières identiques sans cycling', () {
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
        preferences: const MacroDistributionPreferences(
          carbCyclingAmplitudePercentage: 0,
        ),
      );
      for (final target in result.days) {
        expect(target.exerciseCaloriesKcal, 0.0);
        expect(
          target.caloriesKcal,
          closeTo(result.calculation.targetCaloriesKcal, 1e-7),
        );
      }
    });

    test('transition et sport : dépense sportive retirée de la moyenne', () {
      const noCycling = MacroDistributionPreferences(
        carbCyclingAmplitudePercentage: 0,
      );
      final initial = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(2)],
        preferences: noCycling,
      );
      final target = initial.calculation.targetCaloriesKcal;
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: [day(2)],
        preferences: noCycling,
        transition: transition(target),
      );
      final session = result.days[2].exerciseCaloriesKcal;
      final average = session / 7;
      expect(
        result.days[2].caloriesKcal,
        closeTo(target - 150 + session - average, 1e-7),
      );
      expect(
        result.days[0].caloriesKcal,
        closeTo(target - 200 - average, 1e-7),
      );
    });

    test('une semaine au repos conserve ses journées sans contraste', () {
      final result = service.planWeek(
        weekStart: monday,
        profile: profile(),
        goal: goal(),
        currentWeightKg: 70,
        plannedDays: const [],
      );
      expect(result.isFeasible, isTrue);
      expect(result.days, hasLength(7));
      expect(
        result.distribution.issues,
        contains(NutritionDistributionIssue.noCarbCyclingContrast),
      );
    });

    test('refuse un planning sportif hors semaine', () {
      expect(
        () => service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: [day(7)],
        ),
        throwsArgumentError,
      );
    });

    test(
      'deux séances le même jour : une seule journée, dépenses cumulées',
      () {
        final doubleDay = PlannedActiveDay(
          id: 'double',
          weekPlanId: 'week-1',
          date: monday,
          sessions: const [
            PlannedSession(
              id: 'run',
              sportType: SportType.running,
              intensity: ActivityIntensity.moderate,
              durationMinutes: 60,
            ),
            PlannedSession(
              id: 'gym',
              sportType: SportType.gym,
              intensity: ActivityIntensity.high,
              durationMinutes: 30,
            ),
          ],
        );
        final result = service.planWeek(
          weekStart: monday,
          profile: profile(),
          goal: goal(),
          currentWeightKg: 70,
          plannedDays: [doubleDay],
        );
        expect(result.days.first.exerciseCaloriesKcal, closeTo(496.125, 1e-9));
        expect(
          result.calculation.weeklyExerciseCaloriesKcal,
          closeTo(496.125, 1e-9),
        );
        expect(
          result.distribution.weeklyCaloriesKcal,
          closeTo(result.weeklyEnergyBudgetKcal, 1e-7),
        );
      },
    );
  });
}
