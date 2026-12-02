import 'package:makros_models/models.dart';
import 'package:makros_nutrition/nutrition/secondary_nutrition_service.dart';
import 'package:test/test.dart';

void main() {
  group('SecondaryNutritionService', () {
    const service = SecondaryNutritionService();

    test('calculates daily nutritional reference values', () {
      final result = service.calculate(targetCalories: 2000);

      expect(result.fiber, 30.0);
      expect(result.freeSugars, closeTo(50.0, 1e-9));
      expect(result.saturatedFat, closeTo(22.2222222222, 1e-9));
      expect(result.transFat, closeTo(2.2222222222, 1e-9));
      expect(result.salt, 5.0);
      expect(result.potassium, 3510.0);
    });

    test('compares a value to a reference and handles unknown values', () {
      expect(
        service.compareToReference(consumed: 10, reference: 20),
        NutritionComparison.below,
      );

      expect(
        service.compareToReference(consumed: 20, reference: 20),
        NutritionComparison.reached,
      );

      expect(
        service.compareToReference(consumed: 30, reference: 20),
        NutritionComparison.exceeded,
      );

      expect(
        service.compareToReference(consumed: null, reference: 20),
        NutritionComparison.unknown,
      );

      expect(
        service.compareToReference(consumed: double.nan, reference: 20),
        NutritionComparison.unknown,
      );
    });

    test('checks minimum and maximum thresholds correctly', () {
      expect(service.isMinimumAchieved(consumed: 25, reference: 30), isFalse);

      expect(service.isMinimumAchieved(consumed: 30, reference: 30), isTrue);

      expect(service.isMaximumRespected(consumed: 5, reference: 5), isTrue);

      expect(service.isMaximumRespected(consumed: 6, reference: 5), isFalse);

      expect(service.isMaximumRespected(consumed: null, reference: 5), isNull);
    });
  });
}
