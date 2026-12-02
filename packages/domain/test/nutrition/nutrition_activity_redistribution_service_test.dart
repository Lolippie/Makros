import 'package:makros_models/models.dart';
import 'package:makros_nutrition/nutrition/config/nutrition_activity_redistribution_config.dart';
import 'package:makros_nutrition/nutrition/exceptions/nutrition_activity_redistribution_exception.dart';
import 'package:makros_nutrition/nutrition/macro_calculator_service.dart';
import 'package:makros_nutrition/nutrition/nutrition_activity_redistribution_service.dart';
import 'package:makros_nutrition/nutrition/results/macro_calculation_result.dart';
import 'package:makros_nutrition/nutrition/results/nutrition_activity_redistribution_result.dart';
import 'package:test/test.dart';

void main() {
  final monday = DateTime(2026, 11, 2);
  final dates = List.generate(7, (i) => DateTime(2026, 11, 2 + i));
  PlannedActiveDay day(
    int i, {
    bool active = false,
    int minutes = 60,
    SportType sport = SportType.gym,
  }) => PlannedActiveDay(
    id: 'd$i',
    weekPlanId: 'w',
    date: dates[i],
    hasActivity: active,
    sportType: active ? sport : null,
    intensity: active ? ActivityIntensity.moderate : null,
    plannedDurationMinutes: active ? minutes : null,
  );
  List<PlannedActiveDay> week({List<int> active = const [6]}) => [
    for (var i = 0; i < 7; i++) day(i, active: active.contains(i)),
  ];
  Map<DateTime, double> refs(double value) => {
    for (final date in dates) date: value,
  };
  const service = NutritionActivityRedistributionService();

  test('scores historiques running, gym, durée et plafond', () {
    expect(service.calculateActivityScore(day: day(0)), 0);
    expect(
      service.calculateActivityScore(
        day: day(0, active: true, sport: SportType.running),
      ),
      closeTo(1.3, 1e-10),
    );
    expect(
      service.calculateActivityScore(day: day(0, active: true, minutes: 90)),
      closeTo(1.5, 1e-10),
    );
    expect(
      service.calculateActivityScore(
        day: day(0, active: true, minutes: 180, sport: SportType.running),
      ),
      2,
    );
  });

  test('conserve le budget et favorise le jour actif', () {
    final result = service.calculateWeeklyPlan(
      days: week(),
      referenceCaloriesByDate: refs(2200),
      weightKg: 70,
      goalType: GoalType.cut,
    );
    expect(result.days, hasLength(7));
    expect(result.totalPlannedCalories, closeTo(15400, 1e-7));
    expect(
      result.days.last.plannedCalories,
      greaterThan(result.days.first.plannedCalories),
    );
    expect(result.days.every((d) => d.targetMacros != null), isTrue);
  });

  test('repos complet : aucune limitation ni redistribution', () {
    final result = service.calculateWeeklyPlan(
      days: week(active: []),
      referenceCaloriesByDate: refs(2200),
      weightKg: 70,
      goalType: GoalType.maintenance,
    );
    expect(
      result.redistributionLimitedBy,
      ActivityRedistributionLimitReason.none,
    );
    expect(result.limitingDate, isNull);
    expect(result.days.every((d) => d.calorieAdjustment == 0), isTrue);
  });

  test('scores identiques : pas de redistribution', () {
    final result = service.calculateWeeklyPlan(
      days: week(active: [0, 1, 2, 3, 4, 5, 6]),
      referenceCaloriesByDate: refs(2200),
      weightKg: 70,
      goalType: GoalType.maintenance,
    );
    expect(result.days.every((d) => d.calorieAdjustment == 0), isTrue);
  });

  test('plafond de dix calories : diagnostic et budget', () {
    const limited = NutritionActivityRedistributionService(
      config: NutritionActivityRedistributionConfig(
        maxDailyVariationCalories: 10,
      ),
    );
    final result = limited.calculateWeeklyPlan(
      days: week(),
      referenceCaloriesByDate: refs(2500),
      weightKg: 70,
      goalType: GoalType.maintenance,
    );
    expect(
      result.redistributionLimitedBy,
      ActivityRedistributionLimitReason.dailyLimit,
    );
    expect(result.appliedScale, lessThan(result.requestedScale));
    expect(result.limitingDate, isNotNull);
    expect(
      result.days.every((d) => d.calorieAdjustment.abs() <= 10.000001),
      isTrue,
    );
    expect(
      result.totalPlannedCalories,
      closeTo(result.totalReferenceCalories, 1e-7),
    );
  });

  test('une journée initialement infaisable ne finance pas les autres', () {
    const calculator = MacroCalculatorService();
    final min = calculator.calculateMinimumCalories(
      weightKg: 70,
      goalType: GoalType.cut,
    );
    final input = refs(min + 400);
    input[dates[0]] = min - 50;
    final result = service.calculateWeeklyPlan(
      days: week(),
      referenceCaloriesByDate: input,
      weightKg: 70,
      goalType: GoalType.cut,
    );
    expect(result.appliedScale, 0);
    expect(
      result.redistributionLimitedBy,
      ActivityRedistributionLimitReason.minimumCalories,
    );
    expect(result.limitingDate, DateTime.utc(2026, 11, 2));
    expect(result.days.first.macroStatus, MacroCalculationStatus.invalid);
    expect(result.days.first.targetMacros, isNull);
    expect(result.days.every((d) => d.calorieAdjustment.abs() < 1e-8), isTrue);
  });

  test('une référence faisable reste faisable pour chaque objectif', () {
    const calculator = MacroCalculatorService();
    for (final goal in GoalType.values) {
      for (final weight in [50.0, 70.0, 100.0]) {
        final min = calculator.calculateMinimumCalories(
          weightKg: weight,
          goalType: goal,
        );
        for (final margin in [0.0, 1e-7, 20.0, 250.0]) {
          final result = service.calculateWeeklyPlan(
            days: week(),
            referenceCaloriesByDate: refs(min + margin),
            weightKg: weight,
            goalType: goal,
          );
          expect(
            result.days.every(
              (d) => d.macroStatus != MacroCalculationStatus.invalid,
            ),
            isTrue,
          );
          expect(result.days.every((d) => d.targetMacros != null), isTrue);
          expect(
            result.totalPlannedCalories,
            closeTo(result.totalReferenceCalories, 1e-7),
          );
        }
      }
    }
  });

  test('références différentes par date et références hors semaine', () {
    final input = refs(2000);
    for (var i = 3; i < 7; i++) {
      input[dates[i]] = 2100;
    }
    input[DateTime(2026, 11, 15)] = 2400;
    final result = service.calculateWeeklyPlan(
      days: week(active: [0, 2, 4, 6]),
      referenceCaloriesByDate: input,
      weightKg: 65,
      goalType: GoalType.cut,
    );
    expect(result.totalReferenceCalories, 14400);
    expect(result.totalPlannedCalories, closeTo(14400, 1e-7));
  });

  test('dates dupliquées refusées avec erreur typée', () {
    final days = week()..[1] = day(0);
    expect(
      () => service.calculateWeeklyPlan(
        days: days,
        referenceCaloriesByDate: refs(2200),
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsA(
        isA<NutritionActivityRedistributionException>().having(
          (e) => e.code,
          'code',
          NutritionActivityRedistributionErrorCode.duplicateDay,
        ),
      ),
    );
  });

  test('mercredi comme début de semaine refusé', () {
    final shifted = [
      for (var i = 0; i < 7; i++)
        PlannedActiveDay(
          id: '$i',
          weekPlanId: 'w',
          date: DateTime(2026, 11, 4 + i),
          hasActivity: false,
        ),
    ];
    expect(
      () => service.calculateWeeklyPlan(
        days: shifted,
        referenceCaloriesByDate: {for (final d in shifted) d.date: 2200},
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsA(
        isA<NutritionActivityRedistributionException>().having(
          (e) => e.code,
          'code',
          NutritionActivityRedistributionErrorCode.invalidWeekStart,
        ),
      ),
    );
  });

  test('référence manquante refusée', () {
    expect(
      () => service.calculateWeeklyPlan(
        days: week(),
        referenceCaloriesByDate: {monday: 2200},
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsA(
        isA<NutritionActivityRedistributionException>().having(
          (e) => e.code,
          'code',
          NutritionActivityRedistributionErrorCode.missingReference,
        ),
      ),
    );
  });

  test('configuration et durée invalides refusées', () {
    const invalid = NutritionActivityRedistributionService(
      config: NutritionActivityRedistributionConfig(
        maxDailyVariationFraction: 1.1,
      ),
    );
    expect(
      () => invalid.calculateActivityScore(day: day(0)),
      throwsArgumentError,
    );
    expect(
      () =>
          service.calculateActivityScore(day: day(0, active: true, minutes: 0)),
      throwsA(isA<NutritionActivityRedistributionException>()),
    );
  });

  test('entrées non modifiées et résultat immuable', () {
    final input = week().reversed.toList();
    final ids = input.map((d) => d.id).toList();
    final result = service.calculateWeeklyPlan(
      days: input,
      referenceCaloriesByDate: refs(2200),
      weightKg: 70,
      goalType: GoalType.cut,
    );
    expect(input.map((d) => d.id).toList(), ids);
    expect(() => result.days.clear(), throwsUnsupportedError);
    expect(() => result.days.first.macroIssues.clear(), throwsUnsupportedError);
  });

  test('sept jours requis et références civiles dupliquées refusées', () {
    expect(
      () => service.calculateWeeklyPlan(
        days: week().take(6).toList(),
        referenceCaloriesByDate: refs(2200),
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsA(
        isA<NutritionActivityRedistributionException>().having(
          (e) => e.code,
          'code',
          NutritionActivityRedistributionErrorCode.invalidDayCount,
        ),
      ),
    );
    final duplicateRefs = refs(2200);
    duplicateRefs[DateTime(2026, 11, 2, 12)] = 2200;
    expect(
      () => service.calculateWeeklyPlan(
        days: week(),
        referenceCaloriesByDate: duplicateRefs,
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsArgumentError,
    );
  });

  test('les références invalides et le poids non fini sont refusés', () {
    final invalidRefs = refs(2200);
    invalidRefs[dates[0]] = double.nan;
    expect(
      () => service.calculateWeeklyPlan(
        days: week(),
        referenceCaloriesByDate: invalidRefs,
        weightKg: 70,
        goalType: GoalType.cut,
      ),
      throwsArgumentError,
    );
    expect(
      () => service.calculateWeeklyPlan(
        days: week(),
        referenceCaloriesByDate: refs(2200),
        weightKg: double.infinity,
        goalType: GoalType.cut,
      ),
      throwsArgumentError,
    );
  });

  test(
    'le budget est conservé avec références hétérogènes et plafond zéro',
    () {
      const limited = NutritionActivityRedistributionService(
        config: NutritionActivityRedistributionConfig(
          maxDailyVariationCalories: 0,
        ),
      );
      final references = {
        for (var i = 0; i < 7; i++) dates[i]: 1900.0 + i * 75,
      };
      final result = limited.calculateWeeklyPlan(
        days: week(active: [0, 2, 6]),
        referenceCaloriesByDate: references,
        weightKg: 70,
        goalType: GoalType.maintenance,
      );
      expect(result.appliedScale, 0);
      expect(
        result.redistributionLimitedBy,
        ActivityRedistributionLimitReason.dailyLimit,
      );
      for (final day in result.days) {
        expect(day.plannedCalories, day.referenceCalories);
      }
      expect(
        result.totalPlannedCalories,
        closeTo(result.totalReferenceCalories, 1e-7),
      );
    },
  );

  test('un résultat conserve les dates triées sans modifier les entrées', () {
    final input = week(active: [1, 4]).reversed.toList();
    final result = service.calculateWeeklyPlan(
      days: input,
      referenceCaloriesByDate: refs(2200),
      weightKg: 70,
      goalType: GoalType.maintenance,
    );
    expect(result.days.map((d) => d.date).toList(), [
      for (final date in dates) DateTime.utc(date.year, date.month, date.day),
    ]);
    expect(input.first.date, dates.last);
  });

  test('les références extrêmes provoquant un débordement sont refusées', () {
    expect(
      () => service.calculateWeeklyPlan(
        days: week(active: []),
        referenceCaloriesByDate: refs(1e308),
        weightKg: 70,
        goalType: GoalType.maintenance,
      ),
      throwsArgumentError,
    );
  });

  test('les résultats copient défensivement leurs collections', () {
    final mutableIssues = <MacroCalculationIssue>[];
    final entry = ActivityRedistributionDay(
      date: DateTime.utc(2026, 11, 2),
      referenceCalories: 2000,
      plannedCalories: 2000,
      activityScore: 0,
      macroStatus: MacroCalculationStatus.invalid,
      targetMacros: null,
      macroIssues: mutableIssues,
    );
    mutableIssues.add(MacroCalculationIssue.insufficientCalories);
    expect(entry.macroIssues, isEmpty);
    expect(
      () => entry.macroIssues.add(MacroCalculationIssue.insufficientCalories),
      throwsUnsupportedError,
    );
    final mutableDays = <ActivityRedistributionDay>[entry];
    final result = NutritionActivityRedistributionResult(
      days: mutableDays,
      totalReferenceCalories: 2000,
      totalPlannedCalories: 2000,
      requestedScale: 0,
      appliedScale: 0,
      redistributionLimitedBy: ActivityRedistributionLimitReason.none,
      limitingDate: null,
    );
    mutableDays.clear();
    expect(result.days, hasLength(1));
    expect(() => result.days.clear(), throwsUnsupportedError);
  });

  test('une configuration non finie est rejetée', () {
    const invalid = NutritionActivityRedistributionService(
      config: NutritionActivityRedistributionConfig(
        caloriesPerScorePoint: double.infinity,
      ),
    );
    expect(
      () => invalid.calculateActivityScore(day: day(0)),
      throwsArgumentError,
    );
  });

  test('un jour actif sans type de sport est rejeté', () {
    final incomplete = PlannedActiveDay(
      id: 'incomplete',
      weekPlanId: 'w',
      date: dates[0],
      hasActivity: true,
      plannedDurationMinutes: 60,
    );
    expect(
      () => service.calculateActivityScore(day: incomplete),
      throwsArgumentError,
    );
  });

  test('les jours actifs uniformes ne provoquent pas de diagnostic', () {
    final result = service.calculateWeeklyPlan(
      days: week(active: [0, 1, 2, 3, 4, 5, 6]),
      referenceCaloriesByDate: refs(2300),
      weightKg: 70,
      goalType: GoalType.maintenance,
    );
    expect(result.requestedScale, 0);
    expect(result.appliedScale, 0);
    expect(
      result.redistributionLimitedBy,
      ActivityRedistributionLimitReason.none,
    );
    expect(result.limitingDate, isNull);
  });
}
