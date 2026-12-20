import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  final day = DateTime.utc(2026, 12, 22);

  const pasta = Food(
    id: 'pasta',
    name: 'Pâtes',
    macros: Macros(
      calories: 350,
      protein: 12,
      carbohydrates: 70,
      fat: 2,
      fiber: 3,
    ),
  );
  const beef = Food(
    id: 'beef',
    name: 'Bœuf haché',
    macros: Macros(calories: 200, protein: 20, carbohydrates: 0, fat: 13),
  );
  const skyr = Food(
    id: 'skyr',
    name: 'Skyr',
    macros: Macros(
      calories: 60,
      protein: 11,
      carbohydrates: 4,
      fat: 0,
      fiber: 0,
    ),
  );

  // 4 portions : 400 g de pâtes, 500 g de bœuf.
  final bolo = Recipe(
    id: 'bolo',
    userId: 'u1',
    name: 'Bolognaise',
    servings: 4,
    ingredients: [
      MealItem.fromFood(id: 'r-pasta', food: pasta, quantity: 400),
      MealItem.fromFood(id: 'r-beef', food: beef, quantity: 500),
    ],
    createdAt: at,
    updatedAt: at,
  );

  PlannedMeal plan({
    String id = 'p1',
    String? recipeId,
    double? servings,
    List<MealItem> items = const [],
    MealType type = MealType.lunch,
    DateTime? date,
  }) => PlannedMeal(
    id: id,
    userId: 'u1',
    date: date ?? day,
    type: type,
    recipeId: recipeId,
    recipeServings: servings,
    items: items,
    createdAt: at,
    updatedAt: at,
  );

  final skyrItem = MealItem.fromFood(id: 'p-skyr', food: skyr, quantity: 200);

  group('plannedMealMacros', () {
    test('portions de recette + aliments libres', () {
      final macros = plannedMealMacros(
        plan(recipeId: 'bolo', servings: 1.5, items: [skyrItem]),
        recipe: bolo,
      )!;
      // Une portion : 100 g de pâtes + 125 g de bœuf = 600 kcal, 37 g P.
      // 1,5 portion = 900 kcal, 55,5 g P ; skyr 200 g = 120 kcal, 22 g P.
      expect(macros.calories, closeTo(1020, 1e-9));
      expect(macros.protein, closeTo(77.5, 1e-9));
      // Fibres du bœuf inconnues : total inconnu, jamais 0.
      expect(macros.fiber, isNull);
    });

    test('recette manquante ou différente : macros inconnues', () {
      expect(plannedMealMacros(plan(recipeId: 'bolo', servings: 1)), isNull);
      expect(
        plannedMealMacros(plan(recipeId: 'autre', servings: 1), recipe: bolo),
        isNull,
      );
    });
  });

  group('mealFromPlan (« marquer comme mangé »)', () {
    var counter = 0;
    String newId() => 'id-${counter++}';
    setUp(() => counter = 0);

    test('ingrédients mis à l’échelle et figés, nouveaux identifiants', () {
      final meal = mealFromPlan(
        plan(recipeId: 'bolo', servings: 2, items: [skyrItem]),
        recipe: bolo,
        mealId: 'm1',
        newItemId: newId,
        now: at,
      );
      expect(meal.id, 'm1');
      expect(meal.recipeId, 'bolo');
      expect(meal.name, 'Bolognaise');
      expect(meal.date, day);
      expect(meal.type, MealType.lunch);
      expect([for (final i in meal.items) i.id], ['id-0', 'id-1', 'id-2']);
      expect([for (final i in meal.items) i.quantity], [200, 250, 200]);
      expect(
        meal.totalMacros.calories,
        closeTo(
          plannedMealMacros(
            plan(recipeId: 'bolo', servings: 2, items: [skyrItem]),
            recipe: bolo,
          )!.calories,
          1e-9,
        ),
      );
    });

    test('aliments libres seuls', () {
      final meal = mealFromPlan(
        plan(items: [skyrItem]),
        mealId: 'm1',
        newItemId: newId,
        now: at,
      );
      expect(meal.recipeId, isNull);
      expect(meal.items.single.foodId, 'skyr');
    });

    test('recette introuvable : refusé', () {
      expect(
        () => mealFromPlan(
          plan(recipeId: 'bolo', servings: 1),
          mealId: 'm1',
          newItemId: newId,
          now: at,
        ),
        throwsArgumentError,
      );
    });
  });

  group('planDay', () {
    DailyTargetSnapshot target({
      TargetFeasibility feasibility = TargetFeasibility.valid,
    }) => DailyTargetSnapshot(
      userId: 'u1',
      date: day,
      target: feasibility == TargetFeasibility.invalid
          ? null
          : const Macros(
              calories: 2000,
              protein: 150,
              carbohydrates: 200,
              fat: 60,
            ),
      feasibility: feasibility,
      caloriesKcal: 2000,
      referenceCaloriesKcal: 2000,
      exerciseCaloriesKcal: 0,
      calculationVersion: 'v1',
      computedAt: at,
    );

    test('somme des repas et écart avec la cible figée', () {
      final result = planDay(
        date: day,
        plans: [
          plan(recipeId: 'bolo', servings: 1),
          plan(id: 'p2', type: MealType.snack, items: [skyrItem]),
        ],
        recipes: {'bolo': bolo},
        target: target(),
      );
      expect(result.isComplete, isTrue);
      expect(result.planned.calories, closeTo(720, 1e-9));
      expect(result.planned.protein, closeTo(59, 1e-9));
      // Il manque 91 g de protéines.
      expect(result.variance!.difference.protein, closeTo(-91, 1e-9));
    });

    test('recette manquante : total incomplet signalé', () {
      final result = planDay(
        date: day,
        plans: [
          plan(recipeId: 'bolo', servings: 1),
          plan(id: 'p2', items: [skyrItem]),
        ],
        recipes: const {},
      );
      expect(result.isComplete, isFalse);
      expect(result.unresolvedPlanIds, ['p1']);
      expect(result.planned.calories, closeTo(120, 1e-9));
      expect(result.variance, isNull); // pas de cible
    });

    test('jour invalide (A2) : pas d’écart', () {
      final result = planDay(
        date: day,
        plans: [
          plan(items: [skyrItem]),
        ],
        recipes: const {},
        target: target(feasibility: TargetFeasibility.invalid),
      );
      expect(result.variance, isNull);
    });

    test('repas ou cible d’un autre jour : refusé', () {
      expect(
        () => planDay(
          date: day,
          plans: [
            plan(items: [skyrItem], date: DateTime.utc(2026, 12, 23)),
          ],
          recipes: const {},
        ),
        throwsArgumentError,
      );
      expect(
        () => planDay(
          date: DateTime.utc(2026, 12, 23),
          plans: const [],
          recipes: const {},
          target: target(),
        ),
        throwsArgumentError,
      );
    });
  });
}
