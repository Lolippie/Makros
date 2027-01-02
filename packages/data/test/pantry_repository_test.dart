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
  late PantryRepository pantry;

  const rice = Food(
    id: 'rice',
    name: 'riz',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );
  const egg = Food(
    id: 'egg',
    name: 'Œuf',
    servingSize: 50,
    macros: Macros(calories: 143, protein: 12.6, carbohydrates: 0.7, fat: 9.5),
  );

  PantryItem item(
    Food food, {
    QuantityUnit? unit,
    double? available,
    String userId = user,
  }) => PantryItem.fromFood(
    userId: userId,
    food: food,
    unit: unit,
    availableQuantity: available,
    now: now,
  );

  setUp(() {
    now = DateTime.utc(2026, 12, 20, 10);
    db = MakrosDatabase(NativeDatabase.memory());
    pantry = PantryRepository(db, clock: () => now);
  });

  tearDown(() => db.close());

  test('ajouter, relire trié par nom, par utilisateur', () async {
    await pantry.setItem(item(egg, unit: QuantityUnit.serving, available: 6));
    await pantry.setItem(item(rice));
    await pantry.setItem(item(rice, userId: 'u2'));

    final items = await pantry.items(user);
    expect([for (final i in items) i.foodName], ['riz', 'Œuf']);
    final eggs = await pantry.item(user, 'egg');
    expect(eggs!.unit, QuantityUnit.serving);
    expect(eggs.availableBaseQuantity, 300);
    expect((await pantry.item(user, 'rice'))!.availableQuantity, isNull);
  });

  test(
    'mise à jour de la quantité : une seule ligne, version incrémentée',
    () async {
      await pantry.setItem(item(rice, available: 500));
      now = now.add(const Duration(hours: 1));
      await pantry.setItem(item(rice, available: 200));
      final rows = await db.select(db.pantryItems).get();
      expect(rows, hasLength(1));
      expect(rows.single.availableQuantity, 200);
      expect(rows.single.version, 2);
      expect(rows.single.createdAt, DateTime.utc(2026, 12, 20, 10));
    },
  );

  test('retirer puis rajouter : ligne réutilisée', () async {
    await pantry.setItem(item(rice));
    await pantry.removeItem(user, 'rice');
    expect(await pantry.items(user), isEmpty);
    expect(await pantry.item(user, 'rice'), isNull);
    await pantry.setItem(item(rice, available: 100));
    expect((await pantry.item(user, 'rice'))!.availableQuantity, 100);
    expect(await db.select(db.pantryItems).get(), hasLength(1));
  });

  test(
    'synchronisation : même aliment sur deux appareils, une ligne',
    () async {
      final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
      await acceptPrivacyPolicy(db, user);
      final other = MakrosDatabase(NativeDatabase.memory());
      addTearDown(other.close);
      final otherPantry = PantryRepository(other, clock: () => now);

      await pantry.setItem(item(rice, available: 500));
      await SyncEngine(db, remote, userId: user, clock: () => now).sync();
      now = now.add(const Duration(minutes: 5));
      await otherPantry.setItem(item(rice, available: 150));
      await SyncEngine(other, remote, userId: user, clock: () => now).sync();
      await SyncEngine(db, remote, userId: user, clock: () => now).sync();

      expect(remote.rows('pantry_items'), hasLength(1));
      expect((await pantry.item(user, 'rice'))!.availableQuantity, 150);
    },
  );

  test('export RGPD : garde-manger inclus', () async {
    await pantry.setItem(item(rice));
    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(((data['pantry_items']! as List).single as Map)['food_id'], 'rice');
  });

  test('migration v4 → v5 : table ajoutée', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v5 = MakrosDatabase(NativeDatabase(file));
      await PantryRepository(v5).items(user); // ouvre la base
      await v5.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      ); // v10
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v5.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v5.customStatement('DROP TABLE user_consents'); // v13
      await v5.customStatement('DROP TABLE exercise_settings'); // v15
      await v5.customStatement('DROP TABLE workout_sets'); // v12
      await v5.customStatement('DROP TABLE workouts'); // v12
      await v5.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v5.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v5.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v5.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v5.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v5.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v5.customStatement('DROP TABLE body_measurements'); // v9
      await v5.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v5.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v5.customStatement('DROP TABLE favorite_foods'); // v8
      await v5.customStatement('DROP TABLE favorite_recipes');
      await v5.customStatement('DROP TABLE shopping_items'); // v7
      await v5.customStatement('DROP TABLE shopping_lists');
      await v5.customStatement('DROP TABLE meal_preferences'); // v6
      await v5.customStatement('DROP TABLE pantry_items');
      await v5.customStatement('PRAGMA user_version = 4');
      await v5.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      final repo = PantryRepository(migrated);
      await repo.setItem(item(rice));
      expect(await repo.items(user), hasLength(1));
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
