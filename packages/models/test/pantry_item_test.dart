import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  const egg = Food(
    id: 'egg',
    name: 'Œuf',
    servingSize: 50,
    macros: Macros(calories: 143, protein: 12.6, carbohydrates: 0.7, fat: 9.5),
  );
  const milk = Food(
    id: 'milk',
    name: 'Lait',
    nutritionBasis: NutritionBasis.per100ml,
    macros: Macros(calories: 46, protein: 3.3, carbohydrates: 4.8, fat: 1.5),
  );

  PantryItem item(Food food, {QuantityUnit? unit, double? available}) =>
      PantryItem.fromFood(
        userId: 'u1',
        food: food,
        unit: unit,
        availableQuantity: available,
        now: at,
      );

  test('copie figée de l’aliment, unité par défaut selon la base', () {
    final p = item(milk);
    expect(p.foodName, 'Lait');
    expect(p.unit, QuantityUnit.milliliter);
    expect(p.macrosPer100.protein, 3.3);
    expect(p.availableBaseQuantity, isNull);
  });

  test('quantité facultative, convertie en g pour les portions', () {
    expect(
      item(egg, unit: QuantityUnit.serving, available: 6).availableBaseQuantity,
      300,
    );
    expect(item(egg, available: 120).availableBaseQuantity, 120);
  });

  test('unité incompatible ou quantité négative refusée', () {
    expect(() => item(milk, unit: QuantityUnit.gram), throwsArgumentError);
    expect(
      () => item(milk, unit: QuantityUnit.serving),
      throwsArgumentError, // pas de taille de portion
    );
    expect(() => item(egg, available: -1), throwsArgumentError);
  });
}
