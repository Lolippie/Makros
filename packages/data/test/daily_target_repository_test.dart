import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

void main() {
  final today = DateTime.utc(2026, 12, 3);
  final yesterday = today.subtract(const Duration(days: 1));
  final tomorrow = today.add(const Duration(days: 1));

  DailyTargetSnapshot snapshot(
    DateTime date, {
    double calories = 2000,
    String user = 'u1',
    bool invalid = false,
  }) => DailyTargetSnapshot(
    userId: user,
    date: date,
    target: invalid
        ? null
        : Macros(calories: calories, protein: 130, carbohydrates: 220, fat: 60),
    feasibility: invalid ? TargetFeasibility.invalid : TargetFeasibility.valid,
    caloriesKcal: calories,
    referenceCaloriesKcal: calories - 100,
    exerciseCaloriesKcal: 300,
    calculationVersion: 'makros-strength-v1/recommended',
    computedAt: DateTime.utc(2026, 12, 3, 8),
    goalId: 'g1',
    weekPlanId: 'w49',
    weightKg: 72.4,
  );

  group('Règle de gel en base', () {
    late MakrosDatabase db;
    late DailyTargetRepository repo;

    setUp(() {
      db = MakrosDatabase(NativeDatabase.memory());
      repo = DailyTargetRepository(
        db,
        clock: () => DateTime.utc(2026, 12, 3, 9),
      );
    });
    tearDown(() => db.close());

    test('passé jamais écrit, aujourd’hui créé, futur créé', () async {
      final report = await repo.saveSnapshots([
        snapshot(yesterday),
        snapshot(today),
        snapshot(tomorrow),
      ], today: today);
      expect(report.saved, [today, tomorrow]);
      expect(report.frozen, [yesterday]);
      expect(await repo.targetOn('u1', yesterday), isNull);
    });

    test('replanification : aujourd’hui figé, demain remplacé', () async {
      await repo.saveSnapshots([
        snapshot(today, calories: 2000),
        snapshot(tomorrow, calories: 2000),
      ], today: today);
      final report = await repo.saveSnapshots([
        snapshot(today, calories: 2600),
        snapshot(tomorrow, calories: 2600),
      ], today: today);
      expect(report.saved, [tomorrow]);
      expect(report.frozen, [today]);
      expect((await repo.targetOn('u1', today))!.caloriesKcal, 2000);
      expect((await repo.targetOn('u1', tomorrow))!.caloriesKcal, 2600);
    });

    test('le lendemain, la cible d’hier ne bouge plus', () async {
      await repo.saveSnapshots([snapshot(tomorrow)], today: today);
      final report = await repo.saveSnapshots([
        snapshot(tomorrow, calories: 3000),
      ], today: tomorrow);
      expect(report.frozen, [tomorrow]);
      expect((await repo.targetOn('u1', tomorrow))!.caloriesKcal, 2000);
      // Deux jours plus tard : jour passé, toujours figé.
      final later = await repo.saveSnapshots([
        snapshot(tomorrow, calories: 3000),
      ], today: tomorrow.add(const Duration(days: 1)));
      expect(later.saved, isEmpty);
    });

    test('jour invalide : aller-retour sans macros', () async {
      await repo.saveSnapshots([
        snapshot(tomorrow, invalid: true),
      ], today: today);
      final read = (await repo.targetOn('u1', tomorrow))!;
      expect(read.feasibility, TargetFeasibility.invalid);
      expect(read.target, isNull);
      expect(read.caloriesKcal, 2000);
      expect(read.calculationVersion, 'makros-strength-v1/recommended');
      expect(read.weekPlanId, 'w49');
      expect(read.weightKg, 72.4);
    });

    test('période, ordre et isolation par utilisateur', () async {
      await repo.saveSnapshots([
        snapshot(tomorrow.add(const Duration(days: 1))),
        snapshot(today),
        snapshot(tomorrow, user: 'u2'),
      ], today: today);
      final week = await repo.targetsBetween(
        'u1',
        today,
        today.add(const Duration(days: 6)),
      );
      expect(week.map((s) => s.date), [
        today,
        tomorrow.add(const Duration(days: 1)),
      ]);
      expect(await repo.targetOn('u1', tomorrow), isNull);
    });

    test('doublon dans un même enregistrement refusé', () async {
      await expectLater(
        repo.saveSnapshots([
          snapshot(tomorrow),
          snapshot(tomorrow),
        ], today: today),
        throwsArgumentError,
      );
    });
  });

  test('synchronisée entre appareils comme les autres tables', () async {
    MakrosDatabase memory() => MakrosDatabase(NativeDatabase.memory());
    final a = memory();
    final b = memory();
    final remote = InMemoryRemoteStore.forDatabase(a)..currentUserId = 'u1';
    await acceptPrivacyPolicy(a, 'u1');
    await DailyTargetRepository(
      a,
    ).saveSnapshots([snapshot(tomorrow)], today: today);
    await SyncEngine(a, remote, userId: 'u1').sync();
    expect(
      remote.rows('daily_target_snapshots').single['feasibility'],
      'valid',
    );
    await SyncEngine(b, remote, userId: 'u1').sync();
    expect(
      (await DailyTargetRepository(b).targetOn('u1', tomorrow))!.caloriesKcal,
      2000,
    );
    await a.close();
    await b.close();
  });

  test('migration v2 → v3 : base existante conservée, table ajoutée', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    final file = File('${dir.path}/makros.sqlite');
    try {
      // Base v3 avec un repas, puis ramenée à l'état v2 (sans la table).
      final v3 = MakrosDatabase(NativeDatabase(file));
      await MealRepository(v3).saveMeal(
        Meal(
          id: 'm1',
          userId: 'u1',
          date: today,
          type: MealType.lunch,
          items: const [],
          createdAt: today,
          updatedAt: today,
        ),
      );
      await v3.customStatement('DROP TABLE daily_target_snapshots');
      // Tables apparues après la v2 (v4 : repas prévus, v5 : garde-manger,
      // v6 : préférences).
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v3.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v3.customStatement('DROP TABLE user_consents'); // v13
      await v3.customStatement('DROP TABLE exercise_settings'); // v15
      await v3.customStatement('DROP TABLE workout_sets'); // v12
      await v3.customStatement('DROP TABLE workouts'); // v12
      await v3.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v3.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v3.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v3.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v3.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v3.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v3.customStatement('DROP TABLE body_measurements'); // v9
      await v3.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v3.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v3.customStatement('DROP TABLE favorite_foods'); // v8
      await v3.customStatement('DROP TABLE favorite_recipes');
      await v3.customStatement('DROP TABLE shopping_items'); // v7
      await v3.customStatement('DROP TABLE shopping_lists');
      await v3.customStatement('DROP TABLE meal_preferences');
      await v3.customStatement('DROP TABLE pantry_items');
      await v3.customStatement('DROP TABLE planned_meal_items');
      await v3.customStatement('DROP TABLE planned_meals');
      await v3.customStatement('PRAGMA user_version = 2');
      await v3.close();

      // Réouverture : migration automatique vers v3.
      final migrated = MakrosDatabase(NativeDatabase(file));
      expect(
        (await MealRepository(migrated).mealsOn('u1', today)),
        hasLength(1),
      );
      final report = await DailyTargetRepository(
        migrated,
      ).saveSnapshots([snapshot(tomorrow)], today: today);
      expect(report.saved, [tomorrow]);
      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.single, migrated.schemaVersion);
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
