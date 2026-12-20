import 'dart:convert';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

class _FailingRemote implements AccountRemote {
  @override
  Future<void> deleteAccount() async => throw StateError('hors ligne');
}

void main() {
  const user = 'u1';
  final day = DateTime.utc(2026, 12, 20);
  final now = DateTime.utc(2026, 12, 20, 10);
  late MakrosDatabase db;
  late PrivacyService privacy;
  late MealRepository meals;
  late FoodRepository foods;
  late MeasurementRepository measurements;

  const rice = Food(
    id: 'rice',
    name: 'Riz',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );

  Meal meal(String id, {String userId = user}) => Meal(
    id: id,
    userId: userId,
    date: day,
    type: MealType.lunch,
    items: [MealItem.fromFood(id: '$id-i', food: rice, quantity: 150)],
    createdAt: day,
    updatedAt: day,
  );

  Future<void> seed() async {
    await foods.saveFood(rice, userId: user);
    await foods.saveFood(
      const Food(
        id: 'off-oats',
        name: 'Flocons',
        macros: Macros(calories: 370, protein: 13, carbohydrates: 60, fat: 7),
      ),
      source: FoodSource.openFoodFacts,
    );
    await meals.saveMeal(meal('m1'));
    await meals.saveMeal(meal('m2'));
    await meals.deleteMeal('m2');
    await meals.saveMeal(meal('other', userId: 'u2'));
    await measurements.saveWeight(
      WeightHistory(id: 'w1', userId: user, weight: 70, measuredAt: day),
    );
  }

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    privacy = PrivacyService(db, clock: () => now);
    meals = MealRepository(db, clock: () => now);
    foods = FoodRepository(db, clock: () => now);
    measurements = MeasurementRepository(db, clock: () => now);
  });

  tearDown(() => db.close());

  group('Export (F12)', () {
    test('en-tête versionné et une section par table synchronisée', () async {
      final export = await privacy.exportData(user);
      expect(export['format'], 'makros-export');
      expect(export['formatVersion'], 1);
      expect(export['schemaVersion'], db.schemaVersion);
      expect(export['exportedAt'], now.toIso8601String());
      expect(export['userId'], user);
      expect(
        (export['data']! as Map).keys,
        unorderedEquals(db.syncedTables.map((t) => t.actualTableName)),
      );
    });

    test('données actives de l’utilisateur seulement', () async {
      await seed();
      final data = (await privacy.exportData(user))['data']! as Map;
      List<Object?> ids(String table) => [
        for (final row in data[table]! as List) (row as Map)['id'],
      ];

      // Repas supprimé et repas d'un autre utilisateur absents,
      // ainsi que leurs lignes enfants.
      expect(ids('meals'), ['m1']);
      expect(ids('meal_items'), ['m1-i']);
      // Cache Open Food Facts exclu (pas une donnée personnelle).
      expect(ids('foods'), ['rice']);
      expect(ids('weight_entries'), ['w1']);
    });

    test('colonnes techniques retirées, booléens en JSON', () async {
      await seed();
      await meals.setManualValidation(
        user,
        DateTime.utc(2026, 12, 21),
        validated: true,
      );
      final data = (await privacy.exportData(user))['data']! as Map;
      final row = (data['meals']! as List).single as Map;
      expect(row.containsKey('deleted_at'), isFalse);
      expect(row.containsKey('version'), isFalse);
      expect(row['created_at'], isA<String>());
      final validation = (data['daily_validations']! as List).single as Map;
      expect(validation['manually_validated'], isTrue);
    });

    test('JSON valide et relisible', () async {
      await seed();
      final decoded = jsonDecode(await privacy.exportJson(user)) as Map;
      expect(decoded['format'], 'makros-export');
    });
  });

  group('Suppression (F12)', () {
    test('effacement local : état de première installation', () async {
      await seed();
      await privacy.wipeLocalData();
      for (final table in db.allTables) {
        expect(
          await db.select(table).get(),
          isEmpty,
          reason: table.actualTableName,
        );
      }
    });

    test('compte : distant puis local, session fermée', () async {
      final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
      await acceptPrivacyPolicy(db, user);
      await seed();
      await SyncEngine(db, remote, userId: user, clock: () => now).sync();
      expect(remote.rows('meals'), isNotEmpty);

      await privacy.deleteAccount(remote);

      expect(remote.currentUserId, isNull);
      expect(remote.rows('meals'), isEmpty);
      expect(remote.rows('weight_entries'), isEmpty);
      expect(await db.select(db.meals).get(), isEmpty);
    });

    test('échec distant : rien n’est effacé localement', () async {
      await seed();
      await expectLater(
        privacy.deleteAccount(_FailingRemote()),
        throwsA(isA<AccountDeletionException>()),
      );
      expect(await db.select(db.meals).get(), isNotEmpty);
    });
  });
}
