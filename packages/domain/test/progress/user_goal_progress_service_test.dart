import 'package:makros_models/models.dart';
import 'package:makros_nutrition/progress/config/weight_progress_config.dart';
import 'package:makros_nutrition/progress/exceptions/goal_progress_exception.dart';
import 'package:makros_nutrition/progress/results/body_fat_goal_progress_result.dart';
import 'package:makros_nutrition/progress/results/goal_progress_result.dart';
import 'package:makros_nutrition/progress/results/user_goal_progress_result.dart';
import 'package:makros_nutrition/progress/results/weight_progress_result.dart';
import 'package:makros_nutrition/progress/user_goal_progress_service.dart';
import 'package:test/test.dart';

void main() {
  final day = DateTime.utc(2026, 11, 6);
  final start = DateTime.utc(2026, 11, 1);

  const service = UserGoalProgressService();

  UserGoal goal({
    GoalType type = GoalType.cut,
    double? target = 60,
    bool achieved = false,
    DateTime? achievedAt,
    DateTime? from,
    DateTime? until,
  }) => UserGoal(
    id: 'goal-1',
    userId: 'user-1',
    type: type,
    targetWeight: target,
    targetWeightAchieved: achieved,
    targetWeightAchievedAt: achieved ? (achievedAt ?? start) : achievedAt,
    startDate: from ?? start,
    endDate: until,
  );

  WeightProgressResult analysis({
    double? current = 60,
    bool fresh = true,
    bool recalc = false,
    String user = 'user-1',
    DateTime? asOf,
    DateTime? cutoff,
    double? target = 60,
    double tolerance = 1.0,
  }) => WeightProgressResult(
    userId: user,
    asOfDay: asOf ?? day,
    earliestMeasurementDate: cutoff,
    referenceWeightKg: 65,
    currentTrendWeightKg: current,
    previousTrendWeightKg: null,
    changeFromReferenceKg: null,
    changeBetweenWindowsKg: null,
    weeklyWeightChangeKg: null,
    targetWeightKg: target,
    remainingToTargetKg: null,
    measurementDaysInCurrentWindow: current == null ? 0 : 3,
    measurementDaysInPreviousWindow: 0,
    lastMeasurementDate: current == null ? null : day,
    isTrendFresh: fresh,
    trendStatus: WeightTrendStatus.unknown,
    shouldSuggestRecalculation: recalc,
    goalToleranceKg: tolerance,
    comparisonEpsilonKg: 1e-9,
  );

  group('Tolérance de 1 kg : affichage seulement', () {
    ({WeightGoalState state, bool exceeded, bool mark}) evaluate(
      GoalType type,
      double current,
    ) {
      final result = service.analyze(
        goal: goal(type: type),
        asOf: day,
        weightProgress: analysis(cutoff: start, current: current),
        nutritionWeightProgress: null,
      );
      expect(result.weightError, isNull);
      return (
        state: result.weightProgress!.weightGoalState,
        exceeded: result.weightProgress!.hasExceededWeightTarget,
        mark: result.shouldMarkWeightAchieved,
      );
    }

    test('valeur par défaut de la configuration : 1 kg', () {
      expect(const WeightProgressConfig().goalToleranceKg, 1.0);
    });

    test('cut : proche dans la tolérance, sans marqueur', () {
      final r = evaluate(GoalType.cut, 60.6);
      expect(r.state, WeightGoalState.near);
      expect(r.mark, isFalse);
    });

    test('cut : cible atteinte ou franchie, marqueur proposé', () {
      expect(evaluate(GoalType.cut, 60.0).state, WeightGoalState.reached);
      expect(evaluate(GoalType.cut, 59.6).mark, isTrue);
      final crossed = evaluate(GoalType.cut, 58.5);
      expect(crossed.state, WeightGoalState.reached);
      expect(crossed.exceeded, isTrue);
      expect(crossed.mark, isTrue);
    });

    test('cut : hors tolérance, non atteint', () {
      expect(evaluate(GoalType.cut, 61.5).state, WeightGoalState.notReached);
    });

    test('bulk : sous la cible dans la tolérance = proche', () {
      final r = evaluate(GoalType.bulk, 59.4);
      expect(r.state, WeightGoalState.near);
      expect(r.mark, isFalse);
      expect(evaluate(GoalType.bulk, 60.0).mark, isTrue);
      expect(evaluate(GoalType.bulk, 60.4).state, WeightGoalState.reached);
    });

    test('maintenance : zone de stabilité, jamais de marqueur', () {
      final r = evaluate(GoalType.maintenance, 60.8);
      expect(r.state, WeightGoalState.reached);
      expect(r.mark, isFalse);
      expect(
        evaluate(GoalType.maintenance, 61.5).state,
        WeightGoalState.notReached,
      );
    });
  });

  group('Évaluation de l’objectif de poids', () {
    test('atteinte fraîche et filtrée : propose le marquage', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: analysis(recalc: true),
      );

      expect(result.evaluationState, UserGoalEvaluationState.evaluated);

      expect(result.weightError, isNull);
      expect(result.weightProgress, isNotNull);

      expect(result.weightProgress!.weightGoalState, WeightGoalState.reached);

      expect(result.shouldMarkWeightAchieved, isTrue);
      expect(result.shouldMarkBodyFatAchieved, isFalse);

      expect(result.shouldSuggestNutritionRecalculation, isTrue);
    });

    test('analyse périmée : pas de marquage', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start, fresh: false),
        nutritionWeightProgress: null,
      );

      expect(result.weightError, isNull);

      expect(result.weightProgress!.weightGoalState, WeightGoalState.stale);

      expect(result.shouldMarkWeightAchieved, isFalse);
    });

    test('objectif déjà atteint : pas de nouveau marquage', () {
      final result = service.analyze(
        goal: goal(achieved: true),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: null,
      );

      expect(result.weightError, isNull);

      expect(result.weightProgress!.weightGoalState, WeightGoalState.reached);

      expect(result.shouldMarkWeightAchieved, isFalse);
    });

    test('maintenance : jamais de marquage historique', () {
      final result = service.analyze(
        goal: goal(type: GoalType.maintenance),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: null,
      );

      expect(result.weightError, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);
    });

    test('aucune analyse : aucun marquage', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: null,
        nutritionWeightProgress: null,
      );

      expect(result.evaluationState, UserGoalEvaluationState.noAnalysis);

      expect(result.weightProgress, isNull);
      expect(result.weightError, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);
      expect(result.shouldMarkBodyFatAchieved, isFalse);
    });
  });

  group('Erreurs métier du poids', () {
    test('analyse non filtrée : erreur dans weightError', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(),
        nutritionWeightProgress: null,
      );

      expect(result.weightProgress, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);

      expect(
        result.weightError,
        isA<GoalProgressException>().having(
          (e) => e.code,
          'code',
          GoalProgressErrorCode.measurementPeriodMismatch,
        ),
      );
    });

    test('analyse à une autre date : erreur dans weightError', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(
          cutoff: start,
          asOf: day.subtract(const Duration(days: 1)),
        ),
        nutritionWeightProgress: null,
      );

      expect(result.weightProgress, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);

      expect(
        result.weightError,
        isA<GoalProgressException>().having(
          (e) => e.code,
          'code',
          GoalProgressErrorCode.analysisDateMismatch,
        ),
      );
    });

    test('autre utilisateur : erreur dans weightError', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start, user: 'other'),
        nutritionWeightProgress: null,
      );

      expect(result.weightProgress, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);

      expect(
        result.weightError,
        isA<GoalProgressException>().having(
          (e) => e.code,
          'code',
          GoalProgressErrorCode.userMismatch,
        ),
      );
    });

    test('erreur de poids : recalcul nutritionnel conservé', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(),
        nutritionWeightProgress: analysis(recalc: true),
      );

      expect(
        result.weightError,
        isA<GoalProgressException>().having(
          (e) => e.code,
          'code',
          GoalProgressErrorCode.measurementPeriodMismatch,
        ),
      );

      expect(result.weightProgress, isNull);
      expect(result.shouldMarkWeightAchieved, isFalse);

      expect(result.nutritionError, isNull);

      expect(result.shouldSuggestNutritionRecalculation, isTrue);
    });
  });

  group('Indépendance du recalcul nutritionnel', () {
    test('sans cible, le recalcul global est conservé', () {
      final result = service.analyze(
        goal: goal(target: null),
        asOf: day,
        weightProgress: null,
        nutritionWeightProgress: analysis(recalc: true),
      );

      expect(result.evaluationState, UserGoalEvaluationState.noTarget);

      expect(result.weightError, isNull);
      expect(result.nutritionError, isNull);

      expect(result.shouldSuggestNutritionRecalculation, isTrue);
    });

    test('objectif inactif : recalcul global conservé', () {
      final result = service.analyze(
        goal: goal(from: day.add(const Duration(days: 1))),
        asOf: day,
        weightProgress: null,
        nutritionWeightProgress: analysis(recalc: true),
      );

      expect(result.evaluationState, UserGoalEvaluationState.inactive);

      expect(result.nutritionError, isNull);

      expect(result.shouldSuggestNutritionRecalculation, isTrue);
    });

    test('sans demande de recalcul : indicateur faux', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: analysis(recalc: false),
      );

      expect(result.nutritionError, isNull);

      expect(result.shouldSuggestNutritionRecalculation, isFalse);
    });

    test('absence d’analyse nutritionnelle : pas de recalcul', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: null,
      );

      expect(result.nutritionError, isNull);

      expect(result.shouldSuggestNutritionRecalculation, isFalse);
    });
  });

  group('Intégrité du résultat', () {
    test('identifiant de l’objectif conservé', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: null,
      );

      expect(result.goalId, 'goal-1');
    });

    test('aucune cible de masse grasse : état noTarget', () {
      final result = service.analyze(
        goal: goal(),
        asOf: day,
        weightProgress: analysis(cutoff: start),
        nutritionWeightProgress: null,
      );

      expect(result.bodyFatProgress, isNotNull);

      expect(result.bodyFatProgress!.state, BodyFatGoalState.noTarget);

      expect(result.bodyFatError, isNull);
      expect(result.shouldMarkBodyFatAchieved, isFalse);
    });
  });
}
