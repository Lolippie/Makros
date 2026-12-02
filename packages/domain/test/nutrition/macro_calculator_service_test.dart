import 'package:makros_models/models.dart';
import 'package:makros_nutrition/nutrition/macro_calculator_service.dart';
import 'package:makros_nutrition/nutrition/config/macro_calculation_config.dart';
import 'package:makros_nutrition/nutrition/config/nutrition_target_distribution_config.dart';
import 'package:makros_nutrition/nutrition/results/macro_calculation_result.dart';
import 'package:test/test.dart';

void main() {
  group('MacroCalculatorService', () {
    const service = MacroCalculatorService();

    test('calculates valid macro targets for maintenance', () {
      final result = service.calculate(
        weightKg: 70,
        targetCalories: 2500,
        goalType: GoalType.maintenance,
      );

      expect(result.status, MacroCalculationStatus.valid);
      expect(result.macros, isNotNull);
      expect(result.macros!.protein, closeTo(126.0, 1e-9));
      expect(result.macros!.fat, closeTo(63.0, 1e-9));
      expect(result.macros!.carbohydrates, closeTo(357.25, 1e-9));
    });

    test('calculates minimum macro calories', () {
      final minimum = service.calculateMinimumCalories(
        weightKg: 65,
        goalType: GoalType.cut,
      );

      expect(minimum, closeTo(988, 1e-9));
    });

    test('marks insufficient calories as invalid', () {
      final result = service.calculate(
        weightKg: 70,
        targetCalories: 500,
        goalType: GoalType.cut,
      );

      expect(result.status, MacroCalculationStatus.invalid);
      expect(
        result.issues,
        contains(MacroCalculationIssue.insufficientCalories),
      );
    });

    test('warns when carbohydrates are too low', () {
      final result = service.calculate(
        weightKg: 65,
        targetCalories: 1100,
        goalType: GoalType.cut,
      );

      expect(result.status, MacroCalculationStatus.warning);
      expect(result.issues, contains(MacroCalculationIssue.lowCarbohydrates));
    });

    test('rejects invalid numeric inputs', () {
      expect(
        () => service.calculate(
          weightKg: 0,
          targetCalories: 2000,
          goalType: GoalType.maintenance,
        ),
        throwsArgumentError,
      );

      expect(
        () => service.calculate(
          weightKg: 70,
          targetCalories: 0,
          goalType: GoalType.maintenance,
        ),
        throwsArgumentError,
      );
    });

    test('rejects an invalid carbohydrate warning threshold', () {
      const invalidService = MacroCalculatorService(
        config: MacroCalculationConfig(carbohydrateWarningPerKg: -1),
      );

      expect(
        () => invalidService.calculate(
          weightKg: 65,
          targetCalories: 2000,
          goalType: GoalType.cut,
        ),
        throwsArgumentError,
      );
    });

    test('accepts a zero carbohydrate warning threshold', () {
      const customService = MacroCalculatorService(
        config: MacroCalculationConfig(carbohydrateWarningPerKg: 0),
      );

      final result = customService.calculate(
        weightKg: 65,
        targetCalories: 1100,
        goalType: GoalType.cut,
      );

      expect(result.status, MacroCalculationStatus.valid);
    });

    test('accepts tiny negative remaining calories within tolerance', () {
      final minimum = service.calculateMinimumCalories(
        weightKg: 65,
        goalType: GoalType.cut,
      );

      final result = service.calculate(
        weightKg: 65,
        targetCalories: minimum - 0.0005,
        goalType: GoalType.cut,
      );

      expect(result.status, MacroCalculationStatus.warning);
      expect(result.macros, isNotNull);
      expect(result.macros!.carbohydrates, 0);
    });

    test('mêmes coefficients que la distribution hebdomadaire', () {
      const recommendations = NutritionTargetDistributionConfig();
      for (final (goal, recommendation) in [
        (GoalType.cut, recommendations.cut),
        (GoalType.maintenance, recommendations.maintenance),
        (GoalType.bulk, recommendations.bulk),
      ]) {
        final result = service.calculate(
          weightKg: 80,
          targetCalories: 3000,
          goalType: goal,
        );
        expect(result.proteinPerKg, recommendation.proteinGramsPerKg);
        expect(result.fatPerKg, recommendation.fatGramsPerKg);
      }
      // Décision du 2 décembre 2026 : 1,0 g/kg de lipides en bulk.
      expect(
        service.calculateMinimumCalories(weightKg: 80, goalType: GoalType.bulk),
        closeTo(80 * 1.8 * 4 + 80 * 1.0 * 9, 1e-9),
      );
    });
  });
}
