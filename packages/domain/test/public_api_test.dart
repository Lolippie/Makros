import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

/// Vérifie que le point d'entrée public expose les services sans conflit
/// de noms (l'app et la couche data n'importent que ce fichier).
void main() {
  test('services principaux accessibles via makros_nutrition.dart', () {
    expect(const NutritionPlanningService(), isNotNull);
    expect(const DailyNutritionService(), isNotNull);
    expect(const WeeklyNutritionService(), isNotNull);
    expect(const WeightProgressService(), isNotNull);
    expect(const BodyFatProgressService(), isNotNull);
    expect(const UserGoalProgressService(), isNotNull);
    expect(Macros.zero.fiber, 0);
  });
}
