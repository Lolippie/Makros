import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

import 'support/privacy.dart';

void main() {
  const user = 'u1';
  final now = DateTime.utc(2026, 12, 20, 10);
  late MakrosDatabase db;
  late MeasurementRepository repo;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = MeasurementRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('masse musculaire : unité gardée, jamais convertie', () async {
    await repo.saveMuscleMass(
      MuscleMassHistory(
        id: 'm1',
        userId: user,
        value: 38.5,
        measuredAt: DateTime.utc(2026, 12, 1),
      ),
    );
    await repo.saveMuscleMass(
      MuscleMassHistory(
        id: 'm2',
        userId: user,
        value: 31.2,
        unit: MuscleMassUnit.kilogram,
        measuredAt: DateTime.utc(2026, 12, 15),
        measurementMethod: 'balance',
      ),
    );
    final all = await repo.muscleMass(user);
    expect(
      [for (final m in all) m.unit],
      [MuscleMassUnit.percent, MuscleMassUnit.kilogram],
    );
    expect(all.last.value, 31.2);
    await repo.deleteMuscleMass('m1');
    expect(await repo.muscleMass(user), hasLength(1));
    expect(
      () =>
          MuscleMassHistory(id: 'x', userId: user, value: 120, measuredAt: now),
      throwsArgumentError,
    );
  });

  test('mensurations : filtre par tour, ordre chronologique', () async {
    for (final (id, type, cm, day) in [
      ('b1', BodyMeasurementType.waist, 82.0, 1),
      ('b2', BodyMeasurementType.hips, 96.0, 1),
      ('b3', BodyMeasurementType.waist, 80.5, 15),
    ]) {
      await repo.saveBodyMeasurement(
        BodyMeasurement(
          id: id,
          userId: user,
          type: type,
          centimeters: cm,
          measuredAt: DateTime.utc(2026, 12, day),
        ),
      );
    }
    final waist = await repo.bodyMeasurements(
      user,
      type: BodyMeasurementType.waist,
    );
    expect([for (final b in waist) b.centimeters], [82.0, 80.5]);
    expect(await repo.bodyMeasurements(user), hasLength(3));
    expect(
      await repo.bodyMeasurements(user, since: DateTime.utc(2026, 12, 10)),
      hasLength(1),
    );
    await expectLater(
      repo.saveBodyMeasurement(
        BodyMeasurement(
          id: 'b1',
          userId: 'autre',
          type: BodyMeasurementType.arm,
          centimeters: 30,
          measuredAt: now,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('synchronisation et export', () async {
    await repo.saveBodyMeasurement(
      BodyMeasurement(
        id: 'b1',
        userId: user,
        type: BodyMeasurementType.waist,
        centimeters: 82,
        measuredAt: now,
      ),
    );
    await repo.saveMuscleMass(
      MuscleMassHistory(
        id: 'm1',
        userId: user,
        value: 31,
        unit: MuscleMassUnit.kilogram,
        measuredAt: now,
      ),
    );
    final remote = InMemoryRemoteStore.forDatabase(db)..currentUserId = user;
    await acceptPrivacyPolicy(db, user);
    await SyncEngine(db, remote, userId: user, clock: () => now).sync();
    final other = MakrosDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await SyncEngine(other, remote, userId: user, clock: () => now).sync();
    final copy = MeasurementRepository(other);
    expect((await copy.bodyMeasurements(user)).single.centimeters, 82);
    expect((await copy.muscleMass(user)).single.unit, MuscleMassUnit.kilogram);

    final data = (await PrivacyService(db).exportData(user))['data']! as Map;
    expect(data['body_measurements'], hasLength(1));
    expect(
      (data['muscle_mass_entries'] as List).single,
      containsPair('unit', 'kilogram'),
    );
  });

  test('migration v8 → v9 : colonne renommée, données gardées', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    try {
      final file = File('${dir.path}/makros.sqlite');
      final v9 = MakrosDatabase(NativeDatabase(file));
      await MeasurementRepository(v9).muscleMass(user); // ouvre la base
      await v9.customStatement(
        'ALTER TABLE daily_target_snapshots DROP COLUMN weight_kg',
      );
      for (final t in [
        'meal_items',
        'recipe_ingredients',
        'planned_meal_items',
      ]) {
        for (final c in ['sugars', 'saturated_fat', 'salt']) {
          await v9.customStatement('ALTER TABLE $t DROP COLUMN $c'); // v14
        }
      }
      await v9.customStatement('DROP TABLE user_consents'); // v13
      await v9.customStatement('DROP TABLE exercise_settings'); // v15
      await v9.customStatement('DROP TABLE workout_sets'); // v12
      await v9.customStatement('DROP TABLE workouts'); // v12
      await v9.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN maintenance_kcal',
      ); // v17
      await v9.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN varies_with_sport',
      ); // v17
      await v9.customStatement(
        'ALTER TABLE user_goals DROP COLUMN protein_grams_per_kg',
      ); // v17
      await v9.customStatement(
        'ALTER TABLE user_goals DROP COLUMN fat_grams_per_kg',
      ); // v17
      await v9.customStatement(
        'ALTER TABLE user_profiles DROP COLUMN pregnant_or_breastfeeding',
      ); // v11
      await v9.customStatement(
        'ALTER TABLE user_goals DROP COLUMN diet_break_start_date',
      ); // v11
      await v9.customStatement('DROP TABLE body_measurements');
      await v9.customStatement(
        'ALTER TABLE muscle_mass_entries RENAME COLUMN value TO percentage',
      );
      await v9.customStatement(
        'ALTER TABLE muscle_mass_entries DROP COLUMN unit',
      );
      await v9.customStatement(
        "INSERT INTO muscle_mass_entries (id, user_id, percentage, measured_at, "
        "created_at, updated_at) VALUES ('old', '$user', 40, "
        "'2026-12-01T00:00:00.000Z', '2026-12-01T00:00:00.000Z', "
        "'2026-12-01T00:00:00.000Z')",
      );
      await v9.customStatement('PRAGMA user_version = 8');
      await v9.close();

      final migrated = MakrosDatabase(NativeDatabase(file));
      final old = (await MeasurementRepository(
        migrated,
      ).muscleMass(user)).single;
      expect(old.value, 40);
      expect(old.unit, MuscleMassUnit.percent);
      expect(
        await MeasurementRepository(migrated).bodyMeasurements(user),
        isEmpty,
      );
      await migrated.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
