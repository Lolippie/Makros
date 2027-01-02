import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

void main() {
  const user = 'u1';
  var now = DateTime.utc(2026, 12, 20, 10);
  late MakrosDatabase db;
  late PreferencesRepository prefs;

  MealPreferences sample({Diet diet = Diet.vegetarian}) => MealPreferences(
    userId: user,
    diet: diet,
    allergies: [' Arachide ', 'arachide', 'Lactose'],
    exclusions: ['Chou-fleur'],
    likes: ['Cuisine italienne'],
    maxPrepMinutes: 30,
    equipment: ['four', 'micro-ondes'],
    servingsPerMeal: 2,
    budget: FoodBudget.medium,
    createdAt: now,
    updatedAt: now,
  );

  setUp(() {
    now = DateTime.utc(2026, 12, 20, 10);
    db = MakrosDatabase(NativeDatabase.memory());
    prefs = PreferencesRepository(db, clock: () => now);
  });

  tearDown(() => db.close());

  test('aller-retour, listes nettoyées (blancs, doublons, tri)', () async {
    expect(await prefs.load(user), isNull);
    await prefs.save(sample());
    final read = (await prefs.load(user))!;
    expect(read.diet, Diet.vegetarian);
    expect(read.allergies, ['Arachide', 'Lactose']);
    expect(read.equipment, ['four', 'micro-ondes']);
    expect(read.maxPrepMinutes, 30);
    expect(read.servingsPerMeal, 2);
    expect(read.budget, FoodBudget.medium);
  });

  test('mise à jour : une ligne, version incrémentée', () async {
    await prefs.save(sample());
    now = now.add(const Duration(hours: 1));
    await prefs.save(sample(diet: Diet.vegan));
    final rows = await db.select(db.mealPreferencesTable).get();
    expect(rows.single.version, 2);
    expect((await prefs.load(user))!.diet, Diet.vegan);
  });

  test('valeurs invalides refusées', () {
    expect(
      () => MealPreferences(
        userId: user,
        maxPrepMinutes: 0,
        createdAt: now,
        updatedAt: now,
      ),
      throwsArgumentError,
    );
    expect(
      () => MealPreferences(
        userId: user,
        servingsPerMeal: 0,
        createdAt: now,
        updatedAt: now,
      ),
      throwsArgumentError,
    );
  });

  test('synchronisation (listes en JSON texte) et export RGPD', () async {
    await prefs.save(sample());
    final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
    await acceptPrivacyPolicy(db, user);
    await SyncEngine(db, remote, userId: user, clock: () => now).sync();
    expect(
      remote.rows('meal_preferences').single['allergies'],
      '["Arachide","Lactose"]',
    );

    final other = MakrosDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await SyncEngine(other, remote, userId: user, clock: () => now).sync();
    expect((await PreferencesRepository(other).load(user))!.likes, [
      'Cuisine italienne',
    ]);

    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(data['meal_preferences'], hasLength(1));
  });

  test('migration v5 → v6 : table ajoutée', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v6 = MakrosDatabase(NativeDatabase(file));
      await PreferencesRepository(v6).load(user); // ouvre la base
      await v6.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      ); // v10
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v6.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v6.customStatement('DROP TABLE user_consents'); // v13
      await v6.customStatement('DROP TABLE exercise_settings'); // v15
      await v6.customStatement('DROP TABLE workout_sets'); // v12
      await v6.customStatement('DROP TABLE workouts'); // v12
      await v6.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v6.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v6.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v6.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v6.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v6.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v6.customStatement('DROP TABLE body_measurements'); // v9
      await v6.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v6.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v6.customStatement('DROP TABLE favorite_foods'); // v8
      await v6.customStatement('DROP TABLE favorite_recipes');
      await v6.customStatement('DROP TABLE shopping_items'); // v7
      await v6.customStatement('DROP TABLE shopping_lists');
      await v6.customStatement('DROP TABLE meal_preferences');
      await v6.customStatement('PRAGMA user_version = 5');
      await v6.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      await PreferencesRepository(migrated).save(sample());
      expect(await PreferencesRepository(migrated).load(user), isNotNull);
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
