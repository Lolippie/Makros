import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  final day = DateTime.utc(2026, 12, 22);

  const chicken = Food(
    id: 'chicken',
    name: 'Poulet',
    macros: Macros(calories: 165, protein: 31, carbohydrates: 0, fat: 3.6),
  );
  const rice = Food(
    id: 'rice',
    name: 'Riz cuit',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const oil = Food(
    id: 'oil',
    name: 'Huile d’olive',
    macros: Macros(calories: 884, protein: 0, carbohydrates: 0, fat: 100),
  );
  const egg = Food(
    id: 'egg',
    name: 'Œuf',
    servingSize: 50,
    macros: Macros(calories: 143, protein: 12.6, carbohydrates: 0.7, fat: 9.5),
  );

  PantryItem pantry(Food food, {QuantityUnit? unit, double? available}) =>
      PantryItem.fromFood(
        userId: 'u1',
        food: food,
        unit: unit,
        availableQuantity: available,
        now: at,
      );

  SolverIngredient ing(Food food, {QuantityUnit? unit, double? available}) =>
      SolverIngredient.fromPantry(
        pantry(food, unit: unit, available: available),
      );

  bool isMultiple(double v, double step) =>
      ((v / step) - (v / step).round()).abs() < 1e-9;

  group('solveQuantities', () {
    const dinner = Macros(
      calories: 650,
      protein: 45,
      carbohydrates: 70,
      fat: 15,
    );

    test('poulet, riz, huile : cible atteinte, arrondi à 5 g', () {
      final result = solveQuantities(
        target: dinner,
        ingredients: [ing(chicken), ing(rice), ing(oil)],
      );
      expect(result.status, SolverStatus.onTarget);
      for (final q in result.quantities) {
        expect(isMultiple(q.quantity, 5), isTrue, reason: q.ingredient.foodId);
      }
      expect(result.achieved.protein, closeTo(45, 4.5));
      expect(result.achieved.calories, closeTo(650, 65));
      // Repas réaliste : environ 250 g de riz, 120 g de poulet, 10 g d'huile.
      final grams = {
        for (final q in result.quantities) q.ingredient.foodId: q.quantity,
      };
      expect(grams['rice'], inInclusiveRange(220, 280));
      expect(grams['chicken'], inInclusiveRange(100, 150));
      expect(grams['oil'], inInclusiveRange(0, 20));
    });

    test('quantité disponible respectée', () {
      final result = solveQuantities(
        target: dinner,
        ingredients: [ing(chicken, available: 80), ing(rice), ing(oil)],
      );
      final chickenQty = result.quantities.first.quantity;
      expect(chickenQty, lessThanOrEqualTo(80));
      // Poulet insuffisant pour 45 g de protéines : approximation signalée.
      expect(result.status, SolverStatus.approximate);
    });

    test('plafond par défaut sans quantité connue (400 g)', () {
      final result = solveQuantities(
        target: const Macros(
          calories: 3000,
          protein: 20,
          carbohydrates: 600,
          fat: 10,
        ),
        ingredients: [ing(rice)],
      );
      expect(result.quantities.single.quantity, 400);
      expect(result.status, SolverStatus.approximate);
    });

    test('aliment en portions : demi-portions', () {
      final result = solveQuantities(
        target: const Macros(
          calories: 230,
          protein: 19,
          carbohydrates: 1,
          fat: 14,
        ),
        ingredients: [ing(egg, unit: QuantityUnit.serving)],
      );
      final eggs = result.quantities.single.quantity;
      expect(isMultiple(eggs, 0.5), isTrue);
      expect(eggs, 3); // 3 œufs = 150 g, 18,9 g de protéines
      final items = result.toMealItems(() => 'i');
      expect(items.single.unit, QuantityUnit.serving);
      expect(items.single.macros.protein, closeTo(18.9, 1e-9));
    });

    test('protéines visées en priorité quand tout ne peut pas coller', () {
      const target = Macros(
        calories: 600,
        protein: 60,
        carbohydrates: 20,
        fat: 10,
      );
      final result = solveQuantities(
        target: target,
        ingredients: [ing(chicken), ing(rice)],
      );
      final got = result.achieved;
      final proteinError = (got.protein - 60).abs() / 60;
      final carbsError = (got.carbohydrates - 20).abs() / 20;
      expect(proteinError, lessThan(0.1));
      expect(proteinError, lessThan(carbsError));
    });

    test('rien à combler : quantités minimales', () {
      final result = solveQuantities(
        target: const Macros(calories: 0, protein: 0, carbohydrates: 0, fat: 0),
        ingredients: [ing(chicken), ing(rice)],
      );
      expect(result.status, SolverStatus.nothingLeft);
      expect([for (final q in result.quantities) q.quantity], [0, 0]);
      expect(result.toMealItems(() => 'i'), isEmpty);
    });

    test('minimum imposé conservé', () {
      final result = solveQuantities(
        target: dinner,
        ingredients: [
          SolverIngredient.fromPantry(pantry(oil), min: 10),
          ing(chicken),
          ing(rice),
        ],
      );
      expect(result.quantities.first.quantity, greaterThanOrEqualTo(10));
    });

    test('déterministe', () {
      List<double> run() => [
        for (final q in solveQuantities(
          target: dinner,
          ingredients: [ing(chicken), ing(rice), ing(oil)],
        ).quantities)
          q.quantity,
      ];
      expect(run(), run());
    });

    test('bornes invalides refusées', () {
      expect(
        () => SolverIngredient(
          foodId: 'x',
          foodName: 'x',
          macrosPer100: chicken.macros,
          min: 50,
          max: 10,
        ),
        throwsArgumentError,
      );
    });
  });

  group('remainingForDay', () {
    DailyTargetSnapshot target({bool invalid = false}) => DailyTargetSnapshot(
      userId: 'u1',
      date: day,
      target: invalid
          ? null
          : const Macros(
              calories: 2000,
              protein: 150,
              carbohydrates: 200,
              fat: 60,
            ),
      feasibility: invalid
          ? TargetFeasibility.invalid
          : TargetFeasibility.valid,
      caloriesKcal: 2000,
      referenceCaloriesKcal: 2000,
      exerciseCaloriesKcal: 0,
      calculationVersion: 'v1',
      computedAt: at,
    );

    // 200 g de poulet : 330 kcal, 62 g P, 0 G, 7,2 L.
    Meal lunch() => Meal(
      id: 'm1',
      userId: 'u1',
      date: day,
      type: MealType.lunch,
      items: [MealItem.fromFood(id: 'a', food: chicken, quantity: 200)],
      createdAt: at,
      updatedAt: at,
    );

    // 250 g de riz : 325 kcal, 6,75 g P, 70 G, 0,75 L.
    PlannedMeal plan(String id, {String? eatenMealId}) => PlannedMeal(
      id: id,
      userId: 'u1',
      date: day,
      type: MealType.dinner,
      items: [MealItem.fromFood(id: '$id-r', food: rice, quantity: 250)],
      eatenMealId: eatenMealId,
      createdAt: at,
      updatedAt: at,
    );

    test('cible − journal − autres repas prévus', () {
      final left = remainingForDay(
        target: target(),
        eaten: [lunch()],
        plans: [plan('snack'), plan('dinner')],
        recipes: const {},
        excludePlanId: 'dinner',
      )!;
      expect(left.macros.calories, closeTo(2000 - 330 - 325, 1e-9));
      expect(left.macros.protein, closeTo(150 - 62 - 6.75, 1e-9));
      expect(left.unresolvedPlanIds, isEmpty);
    });

    test('plan déjà mangé non compté deux fois', () {
      final left = remainingForDay(
        target: target(),
        eaten: [lunch()],
        plans: [plan('lunch-plan', eatenMealId: 'm1')],
        recipes: const {},
      )!;
      expect(left.macros.calories, closeTo(2000 - 330, 1e-9));
    });

    test('part du reste et minimum à 0', () {
      final half = remainingForDay(
        target: target(),
        eaten: [lunch()],
        plans: const [],
        recipes: const {},
        share: 0.5,
      )!;
      expect(half.macros.protein, closeTo((150 - 62) / 2, 1e-9));

      final over = remainingForDay(
        target: target(),
        eaten: [
          for (var i = 0; i < 4; i++)
            Meal(
              id: 'm$i',
              userId: 'u1',
              date: day,
              type: MealType.snack,
              items: [
                MealItem.fromFood(id: 'x$i', food: chicken, quantity: 200),
              ],
              createdAt: at,
              updatedAt: at,
            ),
        ],
        plans: const [],
        recipes: const {},
      )!;
      expect(over.macros.protein, 0); // 248 g mangés pour 150 visés
    });

    test('sans cible ou jour invalide (A2) : null', () {
      expect(
        remainingForDay(
          target: null,
          eaten: const [],
          plans: const [],
          recipes: const {},
        ),
        isNull,
      );
      expect(
        remainingForDay(
          target: target(invalid: true),
          eaten: const [],
          plans: const [],
          recipes: const {},
        ),
        isNull,
      );
    });

    test('part invalide refusée', () {
      expect(
        () => remainingForDay(
          target: target(),
          eaten: const [],
          plans: const [],
          recipes: const {},
          share: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
