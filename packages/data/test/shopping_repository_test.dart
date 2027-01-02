import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2026, 12, 20, 10);
  final day = DateTime.utc(2026, 12, 22);
  const rice = Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3);
  late MakrosDatabase db;
  late ShoppingRepository repo;

  ShoppingItem riceItem({
    String id = 'i1',
    ShoppingItemStatus status = ShoppingItemStatus.toBuy,
  }) => ShoppingItem(
    id: id,
    shoppingListId: 'l1',
    foodId: 'rice',
    name: 'Riz',
    macrosPer100: rice,
    quantity: 500,
    unit: QuantityUnit.gram,
    store: '  Lidl ',
    status: status,
    createdAt: now,
    updatedAt: now,
  );

  ShoppingItem salt() => ShoppingItem(
    id: 'i2',
    shoppingListId: 'l1',
    name: 'Sel',
    createdAt: now,
    updatedAt: now,
  );

  ShoppingList list(List<ShoppingItem> items) => ShoppingList(
    id: 'l1',
    userId: user,
    name: 'Semaine 52',
    fromDate: day,
    toDate: day.add(const Duration(days: 6)),
    items: items,
    createdAt: now,
    updatedAt: now,
  );

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = ShoppingRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('aller-retour : articles, valeurs figées, ordre, magasin', () async {
    await repo.saveList(list([riceItem(), salt()]));
    final saved = (await repo.lists(user)).single;
    expect(saved.fromDate, day);
    expect(saved.items.map((i) => i.id), ['i1', 'i2']);
    expect(saved.items.first.macrosPer100!.protein, rice.protein);
    expect(saved.items.first.store, 'Lidl');
    expect(saved.items.last.isFood, isFalse);
    expect(await repo.list('autre', 'l1'), isNull);
  });

  test('article retiré de la liste : supprimé', () async {
    await repo.saveList(list([riceItem(), salt()]));
    await repo.saveList(list([salt()]));
    expect((await repo.list(user, 'l1'))!.items.single.id, 'i2');
  });

  test('ranger les courses : garde-manger et article marqué', () async {
    await repo.saveList(list([riceItem()]));
    await repo.setStatus('i1', ShoppingItemStatus.purchased);
    final pantryItem = PantryItem(
      userId: user,
      foodId: 'rice',
      foodName: 'Riz',
      macrosPer100: rice,
      availableQuantity: 500,
      createdAt: now,
      updatedAt: now,
    );
    await repo.recordPutAway(itemIds: ['i1'], pantry: [pantryItem]);

    final item = (await repo.list(user, 'l1'))!.items.single;
    expect(item.addedToPantryAt, now);
    expect(item.readyForPantry, isFalse);
    expect(
      (await PantryRepository(db).item(user, 'rice'))!.availableQuantity,
      500,
    );
    // Jamais deux fois, et le statut d'un article rangé ne bouge plus.
    await expectLater(
      repo.recordPutAway(itemIds: ['i1'], pantry: [pantryItem]),
      throwsStateError,
    );
    await expectLater(
      repo.setStatus('i1', ShoppingItemStatus.toBuy),
      throwsStateError,
    );
  });

  test('ranger un article non acheté : refusé, rien écrit', () async {
    await repo.saveList(list([riceItem()]));
    await expectLater(
      repo.recordPutAway(
        itemIds: ['i1'],
        pantry: [
          PantryItem(
            userId: user,
            foodId: 'rice',
            foodName: 'Riz',
            macrosPer100: rice,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      ),
      throwsStateError,
    );
    expect(await PantryRepository(db).items(user), isEmpty);
  });

  test('suppression, synchronisation et export', () async {
    await repo.saveList(list([riceItem(), salt()]));
    final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
    await acceptPrivacyPolicy(db, user);
    await SyncEngine(db, remote, userId: user, clock: () => now).sync();
    expect(remote.rows('shopping_lists'), hasLength(1));
    expect(remote.rows('shopping_items'), hasLength(2));

    final other = MakrosDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await SyncEngine(other, remote, userId: user, clock: () => now).sync();
    final copy = (await ShoppingRepository(other).lists(user)).single;
    expect(copy.items.first.macrosPer100!.calories, rice.calories);

    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(data['shopping_items'], hasLength(2));

    await repo.deleteList('l1');
    expect(await repo.lists(user), isEmpty);
  });

  test('migration v6 → v7 : tables ajoutées', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v7 = MakrosDatabase(NativeDatabase(file));
      await ShoppingRepository(v7).lists(user); // ouvre la base
      await v7.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      ); // v10
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v7.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v7.customStatement('DROP TABLE user_consents'); // v13
      await v7.customStatement('DROP TABLE exercise_settings'); // v15
      await v7.customStatement('DROP TABLE workout_sets'); // v12
      await v7.customStatement('DROP TABLE workouts'); // v12
      await v7.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v7.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v7.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v7.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v7.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v7.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v7.customStatement('DROP TABLE body_measurements'); // v9
      await v7.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v7.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v7.customStatement('DROP TABLE favorite_foods'); // v8
      await v7.customStatement('DROP TABLE favorite_recipes');
      await v7.customStatement('DROP TABLE shopping_items');
      await v7.customStatement('DROP TABLE shopping_lists');
      await v7.customStatement('PRAGMA user_version = 6');
      await v7.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      await ShoppingRepository(migrated).saveList(list([salt()]));
      expect(await ShoppingRepository(migrated).lists(user), hasLength(1));
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
