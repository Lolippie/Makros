import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2026, 12, 20, 10);
  const skyr = Food(
    id: 'off-123',
    name: 'Skyr',
    macros: Macros(calories: 63, protein: 11, carbohydrates: 4, fat: 0.2),
    servingSize: 150,
  );
  late MakrosDatabase db;
  late FavoriteRepository repo;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = FavoriteRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('aliment : ajout, copie figée, retrait puis remise', () async {
    await repo.addFood(
      FavoriteFood.fromFood(userId: user, food: skyr, now: now),
    );
    final saved = (await repo.foods(user)).single;
    expect(saved.foodName, 'Skyr');
    expect(saved.toFood().servingSize, 150);
    expect(saved.toFood().macros.protein, 11);

    await repo.removeFood(user, 'off-123');
    expect(await repo.foods(user), isEmpty);
    await repo.addFood(
      FavoriteFood.fromFood(userId: user, food: skyr, now: now),
    );
    expect(await repo.foods(user), hasLength(1));
    expect(await db.select(db.favoriteFoods).get(), hasLength(1));
    expect(await repo.foods('autre'), isEmpty);
  });

  test('recette : ajout idempotent et retrait', () async {
    await repo.addRecipe(user, 'r1');
    await repo.addRecipe(user, 'r1');
    expect((await repo.recipes(user)).single.recipeId, 'r1');
    expect((await db.select(db.favoriteRecipes).get()).single.version, 1);
    await repo.removeRecipe(user, 'r1');
    expect(await repo.recipes(user), isEmpty);
  });

  test('synchronisation et export', () async {
    await repo.addFood(
      FavoriteFood.fromFood(userId: user, food: skyr, now: now),
    );
    await repo.addRecipe(user, 'r1');
    final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
    await acceptPrivacyPolicy(db, user);
    await SyncEngine(db, remote, userId: user, clock: () => now).sync();

    final other = MakrosDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await SyncEngine(other, remote, userId: user, clock: () => now).sync();
    // Le cache OFF n'est pas sur l'autre appareil, mais le favori marche.
    expect(
      (await FavoriteRepository(other).foods(user)).single.foodName,
      'Skyr',
    );
    expect(await FavoriteRepository(other).recipes(user), hasLength(1));

    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(data['favorite_foods'], hasLength(1));
    expect(data['favorite_recipes'], hasLength(1));
  });

  test('migration v7 → v8 : tables ajoutées', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v8 = MakrosDatabase(NativeDatabase(file));
      await FavoriteRepository(v8).foods(user); // ouvre la base
      await v8.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      ); // v10
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v8.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v8.customStatement('DROP TABLE user_consents'); // v13
      await v8.customStatement('DROP TABLE exercise_settings'); // v15
      await v8.customStatement('DROP TABLE workout_sets'); // v12
      await v8.customStatement('DROP TABLE workouts'); // v12
      await v8.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v8.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v8.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v8.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v8.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v8.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v8.customStatement('DROP TABLE body_measurements'); // v9
      await v8.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v8.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v8.customStatement('DROP TABLE favorite_foods');
      await v8.customStatement('DROP TABLE favorite_recipes');
      await v8.customStatement('PRAGMA user_version = 7');
      await v8.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      await FavoriteRepository(migrated).addRecipe(user, 'r1');
      expect(await FavoriteRepository(migrated).recipes(user), hasLength(1));
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
