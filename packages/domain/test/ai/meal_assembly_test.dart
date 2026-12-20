import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  final day = DateTime.utc(2026, 12, 22);
  const target = Macros(calories: 600, protein: 45, carbohydrates: 60, fat: 15);

  const chicken = Food(
    id: 'chicken',
    name: 'Blanc de poulet',
    macros: Macros(calories: 165, protein: 31, carbohydrates: 0, fat: 3.6),
  );
  const rice = Food(
    id: 'rice',
    name: 'Riz cuit',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const oil = Food(
    id: 'oil',
    name: "Huile d'olive",
    macros: Macros(calories: 900, protein: 0, carbohydrates: 0, fat: 100),
  );
  const egg = Food(
    id: 'egg',
    name: 'Oeuf',
    macros: Macros(calories: 143, protein: 12.6, carbohydrates: 0.7, fat: 9.5),
    servingSize: 50,
  );

  AiIngredient ing(
    String name,
    double qty, {
    String? pantryId,
    QuantityUnit unit = QuantityUnit.gram,
    bool adjustable = true,
    IngredientRole role = IngredientRole.other,
  }) => AiIngredient(
    name: name,
    pantryFoodId: pantryId,
    role: role,
    approxQuantity: qty,
    unit: unit,
    adjustable: adjustable,
  );

  AiMealProposal proposal(List<AiIngredient> ingredients) => AiMealProposal(
    date: day,
    type: MealType.lunch,
    name: 'Poulet riz',
    servings: 1,
    prepMinutes: 20,
    ingredients: ingredients,
    steps: const ['Cuire.'],
  );

  var counter = 0;
  String newId() => 'id-${counter++}';

  test('relie garde-manger et choix, puis chiffre avec le solveur', () {
    final pantry = [
      PantryItem.fromFood(
        userId: 'u1',
        food: chicken,
        availableQuantity: 150,
        now: at,
      ),
    ];
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([
        ing('poulet', 150, pantryId: 'chicken'),
        ing('riz', 150),
        ing('huile', 5, adjustable: false),
      ]),
      target: target,
      pantry: pantry,
      choices: {1: rice, 2: oil},
      newId: newId,
      now: at,
    );

    expect(result.unlinked, isEmpty);
    final plan = result.plan!;
    expect(plan.name, 'Poulet riz');
    expect(plan.type, MealType.lunch);
    expect(plan.date, day);
    final qty = {for (final i in plan.items) i.foodId: i.quantity};
    expect(qty['chicken'], lessThanOrEqualTo(150), reason: 'stock');
    expect(qty['oil'], 5, reason: 'quantité fixe');
    expect(qty['rice'], lessThanOrEqualTo(450), reason: '3 × la suggestion');
    // Les macros viennent des aliments, pas de l'IA.
    expect(
      result.solution.achieved.protein,
      closeTo(target.protein, target.protein * 0.15),
    );
  });

  test('ingrédient sans aliment : signalé et hors calcul', () {
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([ing('riz', 150), ing('sauce mystère', 20)]),
      target: target,
      pantry: const [],
      choices: {0: rice},
      newId: newId,
      now: at,
    );
    expect(result.unlinked.single.name, 'sauce mystère');
    expect(result.plan!.items.single.foodId, 'rice');
  });

  test('aucun ingrédient relié : pas de plan', () {
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([ing('riz', 150)]),
      target: target,
      pantry: const [],
      newId: newId,
      now: at,
    );
    expect(result.plan, isNull);
    expect(result.unlinked, hasLength(1));
  });

  test('pièces converties en portions, quantité fixe respectée', () {
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([
        ing('oeufs', 2, unit: QuantityUnit.serving, adjustable: false),
        ing('riz', 150),
      ]),
      target: target,
      pantry: const [],
      choices: {0: egg, 1: rice},
      newId: newId,
      now: at,
    );
    final eggs = result.plan!.items.firstWhere((i) => i.foodId == 'egg');
    expect(eggs.unit, QuantityUnit.serving);
    expect(eggs.quantity, 2);
  });

  test('pièce sans taille de portion : quantité libre en grammes', () {
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([
        ing('poulet', 1, unit: QuantityUnit.serving, adjustable: false),
      ]),
      target: target,
      pantry: const [],
      choices: {0: chicken},
      newId: newId,
      now: at,
    );
    final item = result.plan!.items.single;
    expect(item.unit, QuantityUnit.gram);
    expect(item.quantity, greaterThan(1));
  });

  test('même aliment cité deux fois : compté une fois', () {
    final result = assembleMeal(
      userId: 'u1',
      proposal: proposal([ing('riz', 100), ing('riz basmati', 100)]),
      target: target,
      pantry: const [],
      choices: {0: rice, 1: rice},
      newId: newId,
      now: at,
    );
    expect(result.plan!.items, hasLength(1));
  });
}
