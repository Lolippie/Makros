import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  const yogurt = Food(
    id: 'yogurt',
    name: 'Yaourt',
    macros: Macros(
      calories: 60,
      protein: 4,
      carbohydrates: 5,
      fat: 3,
      fiber: 0,
    ),
    servingSize: 125,
  );
  const milk = Food(
    id: 'milk',
    name: 'Lait',
    macros: Macros(calories: 46, protein: 3.2, carbohydrates: 4.8, fat: 1.6),
    nutritionBasis: NutritionBasis.per100ml,
  );

  test('copie figée : corriger la fiche ne change pas l’historique', () {
    final item = MealItem.fromFood(id: 'i1', food: yogurt, quantity: 200);
    // Fiche corrigée plus tard (nouvelle version de l'aliment).
    const corrected = Food(
      id: 'yogurt',
      name: 'Yaourt nature',
      macros: Macros(calories: 999, protein: 0, carbohydrates: 0, fat: 0),
    );
    expect(corrected.id, item.foodId);
    expect(item.foodName, 'Yaourt');
    expect(item.macros.calories, closeTo(120, 1e-9));
  });

  test('unité par défaut = unité de référence de l’aliment', () {
    expect(
      MealItem.fromFood(id: 'a', food: yogurt, quantity: 1).unit,
      QuantityUnit.gram,
    );
    expect(
      MealItem.fromFood(id: 'b', food: milk, quantity: 1).unit,
      QuantityUnit.milliliter,
    );
  });

  test('portion : quantité × taille de portion', () {
    final item = MealItem.fromFood(
      id: 'i1',
      food: yogurt,
      quantity: 2,
      unit: QuantityUnit.serving,
    );
    expect(item.hasCompatibleUnit, isTrue);
    expect(item.baseQuantity, 250);
    expect(item.macros.protein, closeTo(10, 1e-9));
  });

  test('aucune conversion g ↔ ml ni portion de taille inconnue', () {
    final mlOnSolid = MealItem.fromFood(
      id: 'a',
      food: yogurt,
      quantity: 100,
      unit: QuantityUnit.milliliter,
    );
    final servingWithoutSize = MealItem.fromFood(
      id: 'b',
      food: milk,
      quantity: 1,
      unit: QuantityUnit.serving,
    );
    for (final item in [mlOnSolid, servingWithoutSize]) {
      expect(item.hasCompatibleUnit, isFalse);
      expect(() => item.macros, throwsStateError);
    }
  });
}
