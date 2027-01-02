import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

/// Copie simplifiée de `mealFromPlan` (domaine), sans recette : le package
/// data ne dépend pas du domaine.
Meal mealFromPlan(
  PlannedMeal plan, {
  required String mealId,
  required String Function() newItemId,
  required DateTime now,
}) => Meal(
  id: mealId,
  userId: plan.userId,
  date: plan.date,
  type: plan.type,
  items: [
    for (final i in plan.items)
      MealItem(
        id: newItemId(),
        foodId: i.foodId,
        foodName: i.foodName,
        macrosPer100: i.macrosPer100,
        quantity: i.quantity,
      ),
  ],
  createdAt: now,
  updatedAt: now,
);

void main() {
  const user = 'u1';
  final day = DateTime.utc(2026, 12, 22);
  var now = DateTime.utc(2026, 12, 20, 10);
  late MakrosDatabase db;
  late PlannedMealRepository plans;
  late MealRepository meals;

  const skyr = Food(
    id: 'skyr',
    name: 'Skyr',
    macros: Macros(calories: 60, protein: 11, carbohydrates: 4, fat: 0.2),
  );
  const oats = Food(
    id: 'oats',
    name: 'Flocons',
    macros: Macros(calories: 370, protein: 13, carbohydrates: 60, fat: 7),
  );

  PlannedMeal plan({
    String id = 'p1',
    List<MealItem>? items,
    String? recipeId,
    double? servings,
    String userId = user,
    DateTime? date,
  }) => PlannedMeal(
    id: id,
    userId: userId,
    date: date ?? day,
    type: MealType.breakfast,
    recipeId: recipeId,
    recipeServings: servings,
    items:
        items ?? [MealItem.fromFood(id: '$id-skyr', food: skyr, quantity: 200)],
    createdAt: now,
    updatedAt: now,
  );

  setUp(() {
    now = DateTime.utc(2026, 12, 20, 10);
    db = MakrosDatabase(NativeDatabase.memory());
    plans = PlannedMealRepository(db, clock: () => now);
    meals = MealRepository(db, clock: () => now);
  });

  tearDown(() => db.close());

  test('enregistrer puis relire, par jour et par période', () async {
    await plans.savePlan(
      plan(
        recipeId: 'bolo',
        servings: 1.5,
        items: [
          MealItem.fromFood(id: 'a', food: skyr, quantity: 150),
          MealItem.fromFood(id: 'b', food: oats, quantity: 40),
        ],
      ),
    );
    await plans.savePlan(plan(id: 'p2', date: DateTime.utc(2026, 12, 24)));

    final read = (await plans.plansOn(user, day)).single;
    expect(read.recipeId, 'bolo');
    expect(read.recipeServings, 1.5);
    expect([for (final i in read.items) i.foodId], ['skyr', 'oats']);
    expect(read.isEaten, isFalse);
    expect(
      await plans.plansBetween(user, day, DateTime.utc(2026, 12, 28)),
      hasLength(2),
    );
    expect(await plans.plansOn('u2', day), isEmpty);
  });

  test('remplacer : aliments retirés supprimés logiquement', () async {
    await plans.savePlan(
      plan(
        items: [
          MealItem.fromFood(id: 'a', food: skyr, quantity: 150),
          MealItem.fromFood(id: 'b', food: oats, quantity: 40),
        ],
      ),
    );
    await plans.savePlan(
      plan(
        items: [MealItem.fromFood(id: 'b', food: oats, quantity: 60)],
      ),
    );
    final read = (await plans.plansOn(user, day)).single;
    expect(read.items.single.quantity, 60);
    final removed = await (db.select(
      db.plannedMealItems,
    )..where((i) => i.id.equals('a'))).getSingle();
    expect(removed.deletedAt, isNotNull);
  });

  test('repas prévu d’un autre profil : refusé', () async {
    await plans.savePlan(plan());
    expect(() => plans.savePlan(plan(userId: 'u2')), throwsArgumentError);
  });

  test('suppression logique, le repas mangé reste dans le journal', () async {
    await plans.savePlan(plan());
    final p = (await plans.plansOn(user, day)).single;
    var n = 0;
    await plans.markEaten(
      p.id,
      mealFromPlan(p, mealId: 'm1', newItemId: () => 'mi${n++}', now: now),
    );
    await plans.deletePlan(p.id);
    expect(await plans.plansOn(user, day), isEmpty);
    expect(await meals.mealsOn(user, day), hasLength(1));
  });

  group('Marquer comme mangé', () {
    late PlannedMeal saved;
    var n = 0;
    Meal mealOf(PlannedMeal p, {String id = 'm1'}) =>
        mealFromPlan(p, mealId: id, newItemId: () => 'mi${n++}', now: now);

    setUp(() async {
      n = 0;
      await plans.savePlan(plan());
      saved = (await plans.plansOn(user, day)).single;
    });

    test('copie dans le journal et lien conservé', () async {
      await plans.markEaten(saved.id, mealOf(saved));
      final meal = (await meals.mealsOn(user, day)).single;
      expect(meal.id, 'm1');
      expect(meal.items.single.quantity, 200);
      expect((await plans.plansOn(user, day)).single.eatenMealId, 'm1');
    });

    test('révoque la validation manuelle du jour', () async {
      await meals.setManualValidation(user, day, validated: true);
      await plans.markEaten(saved.id, mealOf(saved));
      expect(
        (await meals.manualValidation(user, day))!.manuallyValidated,
        isFalse,
      );
    });

    test('deux fois, ou repas d’un autre jour : refusé', () async {
      final other = mealFromPlan(
        plan(id: 'x', date: DateTime.utc(2026, 12, 23)),
        mealId: 'm9',
        newItemId: () => 'z${n++}',
        now: now,
      );
      expect(() => plans.markEaten(saved.id, other), throwsArgumentError);
      await plans.markEaten(saved.id, mealOf(saved));
      expect(
        () => plans.markEaten(saved.id, mealOf(saved, id: 'm2')),
        throwsStateError,
      );
    });

    test('annuler : repas du journal supprimé, plan intact', () async {
      await plans.markEaten(saved.id, mealOf(saved));
      await plans.unmarkEaten(saved.id);
      expect(await meals.mealsOn(user, day), isEmpty);
      final read = (await plans.plansOn(user, day)).single;
      expect(read.isEaten, isFalse);
      expect(read.items, hasLength(1));
    });
  });

  test('synchronisation et export RGPD des repas prévus', () async {
    await plans.savePlan(plan());
    final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
    await acceptPrivacyPolicy(db, user);
    await SyncEngine(db, remote, userId: user, clock: () => now).sync();
    expect(remote.rows('planned_meals'), hasLength(1));
    expect(remote.rows('planned_meal_items'), hasLength(1));

    final other = MakrosDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await SyncEngine(other, remote, userId: user, clock: () => now).sync();
    final copy = (await PlannedMealRepository(other).plansOn(user, day)).single;
    expect(copy.items.single.foodId, 'skyr');

    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(data['planned_meals'], hasLength(1));
    expect(data['planned_meal_items'], hasLength(1));
  });

  test('migration v3 → v4 : repas conservés, tables ajoutées', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v4 = MakrosDatabase(NativeDatabase(file));
      await MealRepository(v4).saveMeal(
        Meal(
          id: 'm1',
          userId: user,
          date: day,
          type: MealType.lunch,
          items: [MealItem.fromFood(id: 'i1', food: skyr, quantity: 100)],
          createdAt: now,
          updatedAt: now,
        ),
      );
      await v4.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      ); // v10
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v4.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v4.customStatement('DROP TABLE user_consents'); // v13
      await v4.customStatement('DROP TABLE exercise_settings'); // v15
      await v4.customStatement('DROP TABLE workout_sets'); // v12
      await v4.customStatement('DROP TABLE workouts'); // v12
      await v4.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v4.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v4.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v4.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v4.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v4.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v4.customStatement('DROP TABLE body_measurements'); // v9
      await v4.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v4.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v4.customStatement('DROP TABLE favorite_foods'); // v8
      await v4.customStatement('DROP TABLE favorite_recipes');
      await v4.customStatement('DROP TABLE shopping_items'); // v7
      await v4.customStatement('DROP TABLE shopping_lists');
      await v4.customStatement('DROP TABLE meal_preferences'); // v6
      await v4.customStatement('DROP TABLE pantry_items'); // v5
      await v4.customStatement('DROP TABLE planned_meal_items');
      await v4.customStatement('DROP TABLE planned_meals');
      await v4.customStatement('PRAGMA user_version = 3');
      await v4.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      expect(await MealRepository(migrated).mealsOn(user, day), hasLength(1));
      await PlannedMealRepository(migrated).savePlan(plan());
      expect(
        await PlannedMealRepository(migrated).plansOn(user, day),
        hasLength(1),
      );
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
