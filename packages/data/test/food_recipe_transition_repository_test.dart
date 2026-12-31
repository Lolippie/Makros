import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  late MakrosDatabase db;
  final now = DateTime.utc(2026, 12, 2, 9);

  setUp(() => db = MakrosDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  const oats = Food(
    id: 'oats',
    name: 'Flocons d’avoine',
    barcode: '3000000000001',
    macros: Macros(
      calories: 370,
      protein: 13,
      carbohydrates: 60,
      fat: 7,
      fiber: 10,
    ),
  );
  const offOats = Food(
    id: 'off-oats',
    name: 'Flocons OFF',
    barcode: '3000000000001',
    macros: Macros(calories: 365, protein: 12, carbohydrates: 61, fat: 6),
  );
  const milk = Food(
    id: 'milk',
    name: 'Lait 100% demi-écrémé',
    nutritionBasis: NutritionBasis.per100ml,
    macros: Macros(calories: 46, protein: 3.2, carbohydrates: 4.8, fat: 1.6),
  );

  group('FoodRepository', () {
    test('recherche : casse, aliments perso + cache, isolation', () async {
      final repo = FoodRepository(db, clock: () => now);
      await repo.saveFood(oats, userId: 'u1');
      await repo.saveFood(offOats, source: FoodSource.openFoodFacts);
      await repo.saveFood(milk, userId: 'u2');

      expect((await repo.search('u1', 'FLOCONS')).map((f) => f.id), [
        'oats',
        'off-oats',
      ]);
      expect(await repo.search('u1', 'lait'), isEmpty);
      expect(
        (await repo.search('u2', 'lait')).single.nutritionBasis,
        NutritionBasis.per100ml,
      );
      // % et _ sont recherchés littéralement.
      expect((await repo.search('u2', '100%')).single.id, 'milk');
      expect(await repo.search('u1', '   '), isEmpty);
    });

    test('code-barres : la fiche personnelle prime sur le cache', () async {
      final repo = FoodRepository(db, clock: () => now);
      await repo.saveFood(offOats, source: FoodSource.openFoodFacts);
      expect((await repo.byBarcode('u1', '3000000000001'))!.id, 'off-oats');
      await repo.saveFood(oats, userId: 'u1');
      expect((await repo.byBarcode('u1', '3000000000001'))!.id, 'oats');
      expect((await repo.byBarcode('u1', '0'))?.id, isNull);
    });

    test('fibres inconnues conservées, fiche invalide refusée', () async {
      final repo = FoodRepository(db, clock: () => now);
      await repo.saveFood(offOats, source: FoodSource.openFoodFacts);
      expect((await repo.search('u1', 'OFF')).single.macros.fiber, isNull);
      await expectLater(
        repo.saveFood(
          const Food(
            id: 'bad',
            name: 'x',
            macros: Macros(calories: -1, protein: 0, carbohydrates: 0, fat: 0),
          ),
        ),
        throwsArgumentError,
      );
      await repo.deleteFood('off-oats');
      expect(await repo.search('u1', 'OFF'), isEmpty);
      expect((await repo.foods('u1')).any((f) => f.id == 'off-oats'), isFalse);
      await repo.restoreFood('off-oats');
      expect((await repo.foods('u1')).any((f) => f.id == 'off-oats'), isTrue);
    });
  });

  group('RecipeRepository', () {
    Recipe porridge({List<MealItem>? ingredients, int servings = 2}) => Recipe(
      id: 'r1',
      userId: 'u1',
      name: 'Porridge',
      servings: servings,
      ingredients:
          ingredients ??
          [
            MealItem.fromFood(id: 'i1', food: oats, quantity: 80),
            MealItem.fromFood(id: 'i2', food: milk, quantity: 250),
          ],
      steps: const [
        RecipeStep(id: 's1', description: 'Chauffer le lait', order: 0),
        RecipeStep(
          id: 's2',
          description: 'Ajouter les flocons',
          order: 1,
          durationMinutes: 5,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    test(
      'aller-retour : ingrédients figés, étapes ordonnées, portions',
      () async {
        final repo = RecipeRepository(db, clock: () => now);
        await repo.saveRecipe(porridge());
        final read = (await repo.recipe('r1'))!;
        expect(read.ingredients.map((i) => i.id), ['i1', 'i2']);
        expect(read.ingredients[1].unit, QuantityUnit.milliliter);
        expect(read.steps.map((s) => s.description), [
          'Chauffer le lait',
          'Ajouter les flocons',
        ]);
        expect(
          read.macrosPerServing!.calories,
          closeTo((370 * 0.8 + 46 * 2.5) / 2, 1e-9),
        );
        expect((await repo.recipes('u1')).single.name, 'Porridge');
      },
    );

    test('ingrédient retiré et suppression logique', () async {
      final repo = RecipeRepository(db, clock: () => now);
      await repo.saveRecipe(porridge());
      await repo.saveRecipe(
        porridge(
          ingredients: [MealItem.fromFood(id: 'i1', food: oats, quantity: 80)],
        ),
      );
      expect((await repo.recipe('r1'))!.ingredients.single.id, 'i1');
      await repo.deleteRecipe('r1');
      expect(await repo.recipe('r1'), isNull);
      expect(await repo.recipes('u1'), isEmpty);
    });

    test('portions invalides refusées', () async {
      final repo = RecipeRepository(db, clock: () => now);
      await expectLater(
        repo.saveRecipe(porridge(servings: 0)),
        throwsArgumentError,
      );
    });
  });

  group('TransitionRepository', () {
    test('aller-retour d’une transition annulée', () async {
      await ProfileRepository(db, clock: () => now).createGoal(
        UserGoal(
          id: 'g1',
          userId: 'u1',
          type: GoalType.bulk,
          startDate: DateTime.utc(2026, 11, 1),
        ),
      );
      final repo = TransitionRepository(db, clock: () => now);
      final transition = NutritionTransition(
        id: 't1',
        userGoalId: 'g1',
        startingCalories: 2000,
        targetCalories: 2400,
        stepCalories: 100,
        stepDurationDays: 7,
        startDate: DateTime.utc(2026, 11, 2),
        status: NutritionTransitionStatus.cancelled,
        cancelledAt: DateTime.utc(2026, 11, 20),
      );
      await repo.saveTransition(transition);
      final read = (await repo.forGoal('g1')).single;
      expect(read.status, NutritionTransitionStatus.cancelled);
      expect(read.cancelledAt, DateTime.utc(2026, 11, 20));
      expect(read.targetCalories, 2400);
    });

    test('transition orpheline refusée (clé étrangère)', () async {
      final repo = TransitionRepository(db, clock: () => now);
      await expectLater(
        repo.saveTransition(
          NutritionTransition(
            id: 't1',
            userGoalId: 'absent',
            startingCalories: 2000,
            targetCalories: 2400,
            stepCalories: 100,
            stepDurationDays: 7,
            startDate: DateTime.utc(2026, 11, 2),
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}
