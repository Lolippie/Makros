import 'dart:io';

import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 30);

  test('réglages généraux et par exercice, isolés, réinitialisables', () async {
    final db = MakrosDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ExerciseSettingsRepository(db, clock: () => now);
    await repository.save(
      ExerciseSettings(userId: 'u1', restSeconds: 90, bestPeriodDays: 60),
    );
    for (final rest in [150, 180]) {
      await repository.save(
        ExerciseSettings(
          userId: 'u1',
          exercise: 'Squat',
          restSeconds: rest,
          metric: StrengthMetric.volume,
        ),
      );
    }
    expect(await db.select(db.exerciseSettingsTable).get(), hasLength(2));
    final squat = await repository.effective('u1', 'SQUAT');
    expect(
      (squat.restSeconds, squat.bestPeriodDays, squat.metric),
      (180, 60, StrengthMetric.volume),
    );
    expect((await repository.stored('u1', 'Squat')).bestPeriodDays, isNull);
    expect((await repository.effective('u2', 'Squat')).restSeconds, isNull);
    await repository.reset('u1', 'Squat');
    expect((await repository.effective('u1', 'Squat')).restSeconds, 90);
  });

  test('migration v14 → v15 : table ajoutée', () async {
    final dir = await Directory.systemTemp.createTemp('makros_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/makros.sqlite');
    final v14 = MakrosDatabase(NativeDatabase(file));
    await v14.customStatement('DROP TABLE exercise_settings');
    await v14.customStatement('PRAGMA user_version = 14');
    await v14.close();
    final db = MakrosDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final repository = ExerciseSettingsRepository(db, clock: () => now);
    await repository.save(
      ExerciseSettings(userId: 'u1', exercise: 'Dips', restSeconds: 60),
    );
    expect((await repository.effective('u1', 'Dips')).restSeconds, 60);
  });
}
