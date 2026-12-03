import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

/// Flux complet (lot F2) uniquement via l'API publique :
/// profil → objectif → semaine planifiée → repas → bilan du jour
/// → bilan de la semaine → suggestion de recalcul.
void main() {
  final monday = DateTime.utc(2026, 11, 2);
  final asOf = DateTime.utc(2026, 11, 6); // vendredi
  final profile = UserProfile(
    userId: 'u1',
    birthDate: DateTime.utc(1995, 5, 10),
    height: 170,
    gender: Gender.female,
    activityLevel: ActivityLevel.lightlyActive,
    createdAt: monday,
    updatedAt: monday,
  );
  final goal = UserGoal(
    id: 'g1',
    userId: 'u1',
    type: GoalType.cut,
    startDate: DateTime.utc(2026, 10, 1),
  );
  final runMonday = PlannedActiveDay(
    id: 'p-mon',
    weekPlanId: 'w45',
    date: monday,
    sessions: const [
      PlannedSession(
        id: 'run',
        sportType: SportType.running,
        intensity: ActivityIntensity.moderate,
        durationMinutes: 45,
      ),
    ],
  );

  NutritionPlanningResult plan({double weight = 65}) =>
      const NutritionPlanningService().planWeek(
        weekStart: monday,
        profile: profile,
        goal: goal,
        currentWeightKg: weight,
        plannedDays: [runMonday],
      );

  /// Repas reproduisant exactement une cible (aliment « pour 100 g »).
  Meal mealMatching(Macros target, DateTime date) => Meal(
    id: 'meal-${date.day}',
    userId: 'u1',
    date: date,
    type: MealType.lunch,
    items: [
      MealItem.fromFood(
        id: 'i-${date.day}',
        food: Food(id: 'f', name: 'Journée type', macros: target),
        quantity: 100,
      ),
    ],
    createdAt: date,
    updatedAt: date,
  );

  test('planning → bilan du jour → bilan de la semaine', () {
    final week = plan();
    expect(week.isFeasible, isTrue);

    // Lundi (séance) : la cible du planning alimente le bilan.
    final mondayInput = week.dailyInputFor(monday, plannedDay: runMonday);
    expect(mondayInput.plannedDay.sessions, runMonday.sessions);
    expect(mondayInput.macroStatus, isNot(MacroCalculationStatus.invalid));
    final target = mondayInput.plannedDay.targetMacros!;
    expect(target.calories, week.days.first.caloriesKcal);
    // Jour de séance plus riche que la moyenne de la semaine.
    expect(target.calories, greaterThan(week.weeklyEnergyBudgetKcal / 7));

    final daily = const DailyNutritionService();
    final mondayResult = daily.calculate(
      userId: 'u1',
      date: monday,
      asOf: asOf,
      meals: [mealMatching(target, monday)],
      plannedDay: mondayInput.plannedDay,
      macroStatus: mondayInput.macroStatus,
    );
    expect(mondayResult.targetSource, DailyNutritionTargetSource.plannedDay);
    expect(mondayResult.allGoalsReached, isTrue);

    // Mardi : aucun repas → consommation inconnue, pas zéro réussite.
    final tuesday = monday.add(const Duration(days: 1));
    final tuesdayInput = week.dailyInputFor(tuesday, weekPlanId: 'w45');
    expect(tuesdayInput.plannedDay.hasActivity, isFalse);
    final tuesdayResult = daily.calculate(
      userId: 'u1',
      date: tuesday,
      asOf: asOf,
      meals: const [],
      plannedDay: tuesdayInput.plannedDay,
      macroStatus: tuesdayInput.macroStatus,
    );
    expect(tuesdayResult.allGoalsReached, isNull);

    final weekly = const WeeklyNutritionService().calculate(
      userId: 'u1',
      dateInWeek: monday,
      asOf: asOf,
      dailyResults: [mondayResult, tuesdayResult],
    );
    expect(weekly.successfulCompletedDays, 1);
    expect(weekly.evaluatedCompletedDays, 1);
    expect(weekly.unknownDates, [tuesday]);
  });

  test('jour invalide (A2) : pas de cible planifiée, statut transmis', () {
    // Lipides et protéines personnalisés trop élevés : semaine impossible.
    final week = const NutritionPlanningService().planWeek(
      weekStart: monday,
      profile: profile,
      goal: goal,
      currentWeightKg: 65,
      plannedDays: const [],
      preferences: const MacroDistributionPreferences(
        mode: NutritionRecommendationMode.custom,
        proteinGramsPerKg: 10,
        fatGramsPerKg: 5,
      ),
    );
    final input = week.dailyInputFor(monday);
    expect(input.macroStatus, MacroCalculationStatus.invalid);
    expect(input.plannedDay.targetMacros, isNull);

    // Le bilan accepte ces entrées et bascule sur la cible de secours.
    const fallback = Macros(
      calories: 1800,
      protein: 120,
      carbohydrates: 180,
      fat: 60,
    );
    final result = const DailyNutritionService().calculate(
      userId: 'u1',
      date: monday,
      asOf: asOf,
      meals: const [],
      plannedDay: input.plannedDay,
      macroStatus: input.macroStatus,
      fallbackTarget: fallback,
    );
    expect(result.targetSource, DailyNutritionTargetSource.fallback);
    expect(result.hasInvalidPlanning, isTrue);
  });

  test('WeekPlan persistée : même résultat que la liste de journées', () {
    final weekPlan = WeekPlan(
      id: 'w45',
      userId: 'u1',
      weekStart: monday,
      days: [runMonday],
      createdAt: monday,
      updatedAt: monday,
    );
    final fromPlan = const NutritionPlanningService().planWeekPlan(
      weekPlan: weekPlan,
      profile: profile,
      goal: goal,
      currentWeightKg: 65,
    );
    expect(fromPlan.weeklyEnergyBudgetKcal, plan().weeklyEnergyBudgetKcal);
    expect(
      fromPlan.days.map((d) => d.caloriesKcal),
      plan().days.map((d) => d.caloriesKcal),
    );
    final otherUser = WeekPlan(
      id: 'w45',
      userId: 'u2',
      weekStart: monday,
      createdAt: monday,
      updatedAt: monday,
    );
    expect(
      () => const NutritionPlanningService().planWeekPlan(
        weekPlan: otherUser,
        profile: profile,
        goal: goal,
        currentWeightKg: 65,
      ),
      throwsArgumentError,
    );
  });

  test('cible figée : changer d’objectif ne réécrit pas le bilan', () {
    final snapshots = plan().toSnapshots(
      userId: 'u1',
      goalId: goal.id,
      weekPlanId: 'w45',
      computedAt: monday,
    );
    expect(snapshots, hasLength(7));
    expect(
      snapshots.first.calculationVersion,
      'makros-strength-v1/recommended',
    );
    expect(snapshots.first.weekPlanId, 'w45');
    final frozenMonday = snapshots.first;

    // L'objectif passe de cut à bulk : le nouveau planning diffère.
    final bulk = UserGoal(
      id: 'g2',
      userId: 'u1',
      type: GoalType.bulk,
      startDate: DateTime.utc(2026, 11, 4),
    );
    final replanned = const NutritionPlanningService().planWeek(
      weekStart: monday,
      profile: profile,
      goal: bulk,
      currentWeightKg: 65,
      plannedDays: [runMonday],
    );
    expect(
      replanned.days.first.caloriesKcal,
      isNot(closeTo(frozenMonday.caloriesKcal, 1)),
    );

    // Le bilan du lundi s'appuie sur la cible figée, pas sur le recalcul.
    final input = dailyInputFromSnapshot(frozenMonday, plannedDay: runMonday);
    expect(input.plannedDay.sessions, runMonday.sessions);
    final result = const DailyNutritionService().calculate(
      userId: 'u1',
      date: monday,
      asOf: asOf,
      meals: [mealMatching(frozenMonday.target!, monday)],
      plannedDay: input.plannedDay,
      macroStatus: input.macroStatus,
    );
    expect(result.target!.calories, frozenMonday.caloriesKcal);
    expect(result.allGoalsReached, isTrue);
  });

  test('jour invalide figé : sans cible, statut invalid conservé', () {
    final week = const NutritionPlanningService().planWeek(
      weekStart: monday,
      profile: profile,
      goal: goal,
      currentWeightKg: 65,
      plannedDays: const [],
      preferences: const MacroDistributionPreferences(
        mode: NutritionRecommendationMode.custom,
        proteinGramsPerKg: 10,
        fatGramsPerKg: 5,
      ),
    );
    final snapshot = week.toSnapshots(userId: 'u1', computedAt: monday).first;
    expect(snapshot.feasibility, TargetFeasibility.invalid);
    expect(snapshot.target, isNull);
    expect(snapshot.calculationVersion, 'custom/custom');
    expect(
      dailyInputFromSnapshot(snapshot).macroStatus,
      MacroCalculationStatus.invalid,
    );
  });

  test('dailyInputFor refuse une date hors semaine ou incohérente', () {
    final week = plan();
    expect(
      () => week.dailyInputFor(monday.add(const Duration(days: 7))),
      throwsArgumentError,
    );
    expect(
      () => week.dailyInputFor(
        monday.add(const Duration(days: 1)),
        plannedDay: runMonday,
      ),
      throwsArgumentError,
    );
  });

  test('pesées → suggestion de recalcul, indépendante de la cible', () {
    final analysis = const WeightProgressService().analyze(
      userId: 'u1',
      referenceWeightKg: 65,
      asOf: asOf,
      measurements: [
        for (final d in [0, 1, 2])
          WeightHistory(
            id: 'w$d',
            userId: 'u1',
            weight: 66.5,
            measuredAt: asOf.subtract(Duration(days: d)),
          ),
      ],
    );
    final progress = const UserGoalProgressService().analyze(
      goal: goal,
      asOf: asOf,
      weightProgress: null,
      nutritionWeightProgress: analysis,
    );
    expect(progress.evaluationState, UserGoalEvaluationState.noTarget);
    expect(progress.shouldSuggestNutritionRecalculation, isTrue);

    // Recalcul accepté : nouvelle semaine au poids observé, budget plus élevé.
    expect(
      plan(weight: 66.5).weeklyEnergyBudgetKcal,
      greaterThan(plan().weeklyEnergyBudgetKcal),
    );
  });
}
